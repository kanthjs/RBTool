# Server parts used by every screen. Sourced inside server() (local = TRUE), so input, output and session are in scope.

run_safe <- function(expr) tryCatch(list(res = expr, err = NULL),
  error = function(e) list(res = NULL, err = sub("^Error in [^:]*: ?", "", conditionMessage(e))))

# Name of the data column chosen for a role (geno, env, block) at the last run of screen p, for the Thai summaries;
# falls back to a Thai word when the role was not chosen
col_lab <- function(p, role, default) {
  v <- rv[[paste0(p, "_set")]][[paste0(p, "_", role)]]
  if (length(v) == 1 && nzchar(v)) v else default
}

# Message naming the roles of screen p that have no column yet, or NULL when all are chosen
roles_missing <- function(p, step, roles) {
  lab <- c(trait = "Trait", geno = "Genotype", env = "Environment", block = "Block", rep = "Replicate")
  no <- roles[!vapply(roles, function(r) { v <- input[[paste0(p, "_", r)]]; length(v) > 0 && all(nzchar(v)) }, NA)]
  if (length(no)) sprintf("ยังไม่ได้เลือกคอลัมน์ของ %s (ขั้นที่ %d Variables) เลือกแล้วกด Run อีกครั้ง", paste(lab[no], collapse = ", "), step)
}
# TRUE when the columns chosen on screen p have Thai names or values; kept at each run for the plots
run_has_thai <- function(p, d) {
  cl <- intersect(unlist(lapply(c("trait", "geno", "env", "block", "rep"), function(r) input[[paste0(p, "_", r)]])), names(d))
  has_thai(cl) || any(vapply(d[cl], function(v) !is.numeric(v) && has_thai(unique(v)), NA))
}
# the data check shown under the variable pickers; also returned, so that the results can repeat its warnings
check_server <- function(p, dat, block = "block", complete = "no") {
  chk <- reactive({
    v <- function(r) input[[paste0(p, "_", r)]] %||% ""
    check_data(dat()$d, list(trait = v("trait"), geno = v("geno"), env = v("env"), block = v(block)), complete)
  })
  output[[paste0(p, "_check")]] <- renderUI(check_box(chk()))
  chk
}

# Inputs of a screen that change its results; once they differ from the values of the last run, the results are greyed
# out (stale_js) and a note offers to run again. The checksum tells a corrected file from the old one of the same name.
settings_of <- function(p, extra = character()) {
  ids <- c(grep(paste0("^", p, "_"), names(input), value = TRUE), extra)
  ids <- sort(ids[!grepl("_pw|_plot|_diag|_tabs|_file$|_dim$|_fmt$|_dpi$|_w$|_h$|_scale$|_err$", ids)])
  f <- input[[paste0(p, "_file")]]
  c(stats::setNames(lapply(ids, function(i) input[[i]]), ids), list(file = if (!is.null(f)) structure(f$name, md5 = unname(tools::md5sum(f$datapath)))))
}
track_stale <- function(p, rv_name, extra = character()) {
  observe({
    now <- settings_of(p, extra)
    then <- rv[[paste0(rv_name, "_set")]]
    session$sendCustomMessage("stale", list(id = paste0(p, "_out"), on = !is.null(then) && !identical(now, then)))
  })
}
msg_ui <- function(p, button) renderUI({
  err <- rv[[paste0(p, "_err")]]; res <- rv[[p]]
  if (!is.null(err)) error_box(err)
  else if (is.null(res)) run_hint(sprintf("\"%s\"", button))
  else if (!identical(settings_of(p, stale_extra[[p]] %||% character()), rv[[paste0(p, "_set")]])) stale_note(paste0("go_", p))
})
copy_btn <- function(id, text_fn, what) observeEvent(input[[id]], session$sendCustomMessage("copy_text", list(text = text_fn(), what = what)))
observeEvent(input$copy_status, showNotification(if (isTRUE(input$copy_status$ok)) "Copied: paste into Excel or Word" else "Copy failed", type = if (isTRUE(input$copy_status$ok)) "message" else "error", duration = 3))

# the diagnostic plots of one model (trait and environment chosen in a select input)
diag_server <- function(p, res_fn) {
  keys <- reactive({ d <- res_fn()$diag; req(d); unique(if (!is.null(d$Environment) && !all(is.na(d$Environment))) paste(d$Trait, "|", d$Environment) else d$Trait) })
  output[[paste0(p, "_diag_pick")]] <- renderUI(if (length(keys()) > 1) selectInput(paste0(p, "_diag_key"), "Trait / environment", keys()))
  plot_fn <- function() {
    d <- res_fn()$diag; req(d)
    if (isTRUE(rv[[paste0(p, "_th")]])) { op <- graphics::par(family = thai_font); on.exit(graphics::par(op)) }
    k <- input[[paste0(p, "_diag_key")]]; if (is.null(k) || !k %in% keys()) k <- keys()[1]
    key <- if (!is.null(d$Environment) && !all(is.na(d$Environment))) paste(d$Trait, "|", d$Environment) else d$Trait
    pb_diag_plot(d[key == k, ], sprintf("Residuals of the model with genotype %s (%s).", if (isTRUE(res_fn()$random)) "random" else "fixed", k))
  }
  output[[paste0(p, "_diag")]] <- renderPlot(plot_fn())
  plot_fn
}

# the warnings above the results of screen p, for its Word report: data check, missing values, comparison of means
run_warnings <- function(p, pw = NULL) c(rv[[paste0(p, "_check")]]$problems, rv[[p]]$missing, pw$warning)

# Tukey / Dunnett comparisons of a screen
pw_server <- function(p, res_fn, geno_fn) {
  pw <- reactiveVal(NULL); pw_err <- reactiveVal(NULL)
  observe({ r <- res_fn(); g <- if (!is.null(r$means)) r$means$Genotype else r$geno$Genotype
    updateSelectizeInput(session, paste0(p, "_pw_control"), choices = sort(unique(g)), selected = sort(unique(g))[1]) })
  observeEvent(res_fn(), { pw(NULL); pw_err(NULL) }, ignoreNULL = FALSE)   # also when the new run fails (NULL)
  observeEvent(input[[paste0("go_", p, "_pw")]], {
    ty <- input[[paste0(p, "_pw_type")]]
    r <- run_safe(withProgress(message = "Comparing means", value = 0.5, if (ty %in% c("LSD", "DMRT"))
      pb_classic_compare(res_fn()$models, geno_fn(), ty, as.numeric(input[[paste0(p, "_pw_alpha")]])) else
      pb_pairwise(res_fn()$models, geno_fn(), input[[paste0(p, "_pw_type")]], as.numeric(input[[paste0(p, "_pw_alpha")]]), input[[paste0(p, "_pw_control")]], all = TRUE,
                  method = if (isTRUE(input[[paste0(p, "_pw_exact")]])) "multcomp" else "emmeans")))
    pw(r$res); pw_err(r$err)
  })
  # one trait / environment at a time: the comparisons are made within each model, so tables of all models together
  # read as if letters could be compared across environments
  key_id <- paste0(p, "_pw_key")
  pw_keys <- reactive({ x <- pw(); unique(c(x$letters$Model, x$table$Model, x$stats$Model)) })
  output[[paste0(p, "_pw_pick")]] <- renderUI({
    k <- pw_keys(); if (length(k) < 2) return(NULL)
    div(class = "d-flex align-items-end gap-3 flex-wrap mb-2",
      selectInput(key_id, "Trait | environment", c(k, "All (one long table)" = "__all__"), width = "320px"),
      p(class = "text-muted small mb-3", "Means are compared within one trait and environment only; letters of different environments are not comparable."))
  })
  pick <- function(df) {
    k <- input[[key_id]]; keys <- pw_keys()
    if (is.null(df) || length(keys) < 2 || identical(k, "__all__")) return(df)
    if (is.null(k) || !k %in% keys) k <- keys[1]
    df <- df[df$Model == k, , drop = FALSE]; df$Model <- NULL; df
  }
  output[[paste0(p, "_pw_out")]] <- renderUI({
    r <- res_fn()
    if (is.null(r)) return(run_hint("the Run button in the sidebar"))
    if (isTRUE(r$random)) return(note_box("The last analysis had genotype random. Mean comparisons need genotype fixed: choose Fixed in step \"Genotype effect\" and run again."))
    if (!is.null(pw_err())) return(error_box(pw_err()))
    x <- pw(); if (is.null(x)) return(p(class = "text-muted", "Choose the comparison and press Compare means."))
    picker <- uiOutput(paste0(p, "_pw_pick"))
    if (isTRUE(x$classic)) return(tagList(picker,
      result_card(sprintf("Letter groups (%s, alpha = %s)", if (x$type == "DMRT") "Duncan's multiple range test" else "Fisher's LSD", x$alpha), html_table(fmt_df(pick(x$letters))),
        p(class = "text-muted small mb-0", "Genotypes sharing a letter do not differ significantly (agricolae::", if (x$type == "DMRT") "duncan.test" else "LSD.test", "), sorted by mean.")),
      result_card("Error term and critical values", html_table(fmt_df(pick(x$stats))))))
    tab <- pick(x$table); if (!isTRUE(input[[paste0(p, "_pw_all")]])) tab <- tab[tab$Significant, ]
    tab$Significant <- ifelse(tab$Significant, "*", "")
    tagList(
      picker,
      if (length(x$warning)) note_box(paste(x$warning, collapse = "; ")),
      if (!is.null(x$letters)) result_card("Letter groups (Tukey)", html_table(fmt_df(pick(x$letters))),
        p(class = "text-muted small mb-0", "Genotypes sharing a letter do not differ significantly at the chosen level (multcompView::multcompLetters), sorted by mean: \"a\" is the group with the highest mean. PBTools does not print letters.")),
      result_card(sprintf("%s comparisons, simultaneous %d%% confidence intervals", x$type, round(100 * (1 - x$alpha))),
        if (!nrow(tab)) p("No pair differs significantly.") else html_table(fmt_df(tab))))
  })
  pw
}

# ---- Live View plots (as RDstat) ----
# width and height in inches of the downloaded plot
export_dims <- function(p) {
  d <- input[[paste0(p, "_dim")]] %||% "std"
  cm <- suppressWarnings(as.numeric(if (d == "custom") c(input[[paste0(p, "_w")]], input[[paste0(p, "_h")]]) else export_sizes[[d]]))
  if (length(cm) != 2 || anyNA(cm)) cm <- export_sizes$std
  pmin(pmax(cm, 3), 60) / 2.54
}
# "Text and point size" (custom size only) enlarges everything by drawing on a smaller canvas of the same proportions
plot_scale <- function(p) if (identical(input[[paste0(p, "_dim")]], "custom")) as.numeric(input[[paste0(p, "_scale")]] %||% 1) else 1
# Devices that also work in Shinylive (webR has no Cairo, so grDevices::png()/svg() fail there and the browser saves
# Shiny's error page as .html): PNG through shiny::plotPNG (ragg when present), SVG through svglite, PDF through pdf().
# pdf() cannot use a font file, so a plot with Thai text (thai = TRUE) goes into the PDF as a 300 dpi picture.
# An SVG or PDF drawn on the smaller canvas of plot_scale() is enlarged to the size asked for, as the resolution does for
# a PNG. SVG: width and height of the <svg> tag; its viewBox keeps the drawing.
svg_enlarge <- function(file, k) if (k != 1) {
  x <- paste(readLines(file, encoding = "UTF-8", warn = FALSE), collapse = "\n")
  at <- regexpr("<svg[^>]*>", x); tag <- regmatches(x, at)
  for (a in c("width", "height")) {
    m <- regmatches(tag, regexec(sprintf("(\\s%s=['\"])([0-9.]+)", a), tag))[[1]]
    if (length(m) == 3) tag <- sub(m[1], sprintf("%s%.2f", m[2], as.numeric(m[3]) * k), tag, fixed = TRUE)
  }
  x <- paste0(substr(x, 1, at - 1), tag, substr(x, at + attr(at, "match.length"), nchar(x)))
  writeLines(enc2utf8(x), file, useBytes = TRUE)
}
# PDF: an update appended to the file written by pdf(), as the PDF format allows: a larger page (MediaBox) and a scaling
# matrix before the content of each page. Text stays text and lines stay lines.
pdf_enlarge <- function(file, k, wh) if (k != 1) {
  raw <- readBin(file, "raw", file.size(file))
  txt <- function(from, to) rawToChar(raw[from:to])
  obj <- function(rx) { at <- grepRaw(rx, raw, all = TRUE, value = FALSE)
    lapply(at, function(i) { e <- grepRaw("endobj", raw, offset = i, fixed = TRUE); txt(i, e + 5) }) }
  pages <- obj("[0-9]+ 0 obj\n<< /Type /Pages ")[[1]]; page <- unlist(obj("[0-9]+ 0 obj\n<< /Type /Page "))
  tail <- txt(max(grepRaw("trailer", raw, fixed = TRUE, all = TRUE)), length(raw))
  size <- as.integer(sub("(?s).*/Size ([0-9]+).*", "\\1", tail, perl = TRUE)); prev <- sub("(?s).*startxref\\s+([0-9]+).*", "\\1", tail, perl = TRUE)
  box <- c(0, 0, wh * 72)   # pdf() rounds the page to whole points
  cm <- sprintf("%.6f 0 0 %.6f 0 0 cm\n", k, k)
  new <- c(sub("MediaBox \\[[^]]*\\]", sprintf("MediaBox [%s]", paste(sprintf("%.2f", box), collapse = " ")), pages),
           sub("/Contents ([0-9]+ 0 R)", sprintf("/Contents [%d 0 R \\1]", size), page),
           sprintf("%d 0 obj\n<< /Length %d >>\nstream\n%sendstream\nendobj", size, nchar(cm), cm))
  id <- as.integer(sub(" .*", "", new)); pos <- length(raw) + 1 + cumsum(c(0, nchar(new, "bytes") + 1))
  xref <- paste0(sprintf("%d 1\n%010d 00000 n \n", id, as.integer(pos[seq_along(new)])), collapse = "")
  add <- paste0("\n", paste0(new, "\n", collapse = ""), "xref\n", xref, "trailer\n",
                sub("/Size [0-9]+", sprintf("/Size %d /Prev %s", size + 1L, prev), sub("(?s)trailer\\s*(<<.*?>>).*", "\\1", tail, perl = TRUE)),
                sprintf("\nstartxref\n%d\n%%%%EOF\n", as.integer(pos[length(pos)])))
  writeBin(c(raw, charToRaw(add)), file)
}
save_plot <- function(g, file, wh, dpi = 300, scale = 1, fmt = tools::file_ext(file), thai = FALSE) {
  w <- wh[1] / scale; h <- wh[2] / scale
  draw <- function() print(g)
  switch(fmt,
    svg = {
      opened <- FALSE
      if (requireNamespace("svglite", quietly = TRUE)) {
        tryCatch({
          svglite::svglite(file, width = w, height = h, bg = "white")
          opened <- TRUE
          draw()
        }, error = function(e) {
          if (opened) grDevices::dev.off()
          opened <<- FALSE
        })
        if (opened) grDevices::dev.off()
      }
      if (!opened) {
        grDevices::svg(file, width = w, height = h, bg = "white")
        tryCatch(draw(), finally = grDevices::dev.off())
      }
      svg_enlarge(file, scale)
    },
    pdf = {
      if (thai) {
        px <- round(c(w, h) * scale * 300)
        cap <- ragg::agg_capture(width = px[1], height = px[2], units = "px", res = 300 * scale, background = "white")
        img <- tryCatch({ draw(); cap(native = TRUE) }, finally = grDevices::dev.off())
        draw <- function() grid::grid.raster(img, width = grid::unit(1, "npc"), height = grid::unit(1, "npc"))
      }
      grDevices::pdf(file, width = w, height = h, bg = "white")
      tryCatch(draw(), finally = grDevices::dev.off())
      pdf_enlarge(file, scale, wh)
    },
    {
      shiny::plotPNG(draw, file, width = round(w * dpi * scale), height = round(h * dpi * scale),
                     res = dpi * scale, bg = "white")
    })
  invisible(file)
}
# Live View (WYSIWYG): laid out at the downloaded size in inches, drawn at the resolution that fits the card on screen,
# so text and points take the same share of the figure as in the file.
# the plot in the Thai font when the last run of screen p had Thai names
with_font <- function(p, g) if (isTRUE(rv[[paste0(p, "_th")]])) plot_thai_font(g) else g
# the plot with the theme, font size and black-and-white choice of its screen
styled_plot <- function(p, plot_fn) apply_plot_style(with_font(p, plot_fn()), input[[paste0(p, "_plot_theme")]] %||% "asis",
                                                     input[[paste0(p, "_plot_fsize")]] %||% 0, isTRUE(input[[paste0(p, "_plot_bw")]]))
render_live_plot <- function(p, plot_fn) renderImage({
  wh <- export_dims(p) / plot_scale(p)
  k <- min(680 / wh[1], 620 / wh[2]); px <- round(wh * k)
  pr <- session$clientData$pixelratio %||% 1
  g <- styled_plot(p, plot_fn); f <- tempfile(fileext = ".png")
  shiny::plotPNG(function() print(g), f, width = px[1] * pr, height = px[2] * pr, res = k * pr)
  list(src = f, width = px[1], height = px[2], contentType = "image/png", alt = "Plot")
}, deleteFile = TRUE)
live_server <- function(p, plot_fn) {
  output[[paste0(p, "_plot")]] <- render_live_plot(p, plot_fn)
  output[[paste0(p, "_live_badge")]] <- renderUI({
    wh <- export_dims(p) * 2.54
    span(class = "badge bg-light text-danger border px-2 py-1", title = "ขนาดและสัดส่วนที่จะได้เมื่อบันทึกภาพ",
         icon("ruler-combined", class = "me-1"), sprintf("%.1f × %.1f ซม. (%.2f:1)", wh[1], wh[2], wh[1] / wh[2]))
  })
  output[[paste0("dl_", p, "_plot")]] <- downloadHandler(
    function() paste0("rbtool_", p, "_plot.", input[[paste0(p, "_fmt")]] %||% "png"),
    function(file) save_plot(styled_plot(p, plot_fn), file, export_dims(p), as.numeric(input[[paste0(p, "_dpi")]] %||% 300), plot_scale(p),
                             fmt = input[[paste0(p, "_fmt")]] %||% "png", thai = isTRUE(rv[[paste0(p, "_th")]])))
}

# template data files offered next to the upload boxes
for (pg in names(template_file)) local({
  pg <- pg
  output[[paste0("tpl_", pg)]] <- downloadHandler(
    function() paste0("rbtool_template_", template_file[[pg]]),
    function(file) file.copy(file.path("examples", template_file[[pg]]), file))
  # the link sits in a collapsed <details>; opening it does not tell Shiny the link is visible, so a suspended link
  # never got its URL and saved the app page (.html) instead of the CSV
  outputOptions(output, paste0("tpl_", pg), suspendWhenHidden = FALSE)
})
