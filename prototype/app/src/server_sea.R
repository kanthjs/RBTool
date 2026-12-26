# Single-environment screen (server). Sourced inside server().

sea_dat <- data_server(input, "sea")

row_label <- function(design) if (design %in% c("RowCol", "AugLS", "LatinRowCol")) "Row" else if (design %in% c("RCB", "AugRCB")) "Block (replicate)" else "Block (incomplete block)"
raw_vars_ui <- function(p, dat, design, multi_trait = TRUE, need_env = FALSE) {
  d <- dat$d; cl <- names(d); e <- dat$ex; num <- trait_cols(d)
  by_row <- design %in% c("RowCol", "AugLS", "LatinRowCol"); g <- guess_roles(d, if (by_row) "row" else "block")
  tagList(
    role_select(paste0(p, "_trait"), if (multi_trait) "Trait(s) to analyse" else "Trait", num, e$trait %||% guess_trait(num), multiple = multi_trait),
    role_select(paste0(p, "_geno"), "Genotype (entry, variety, line)", cl, e$geno %||% g$geno),
    role_select(paste0(p, "_env"), if (need_env) "Environment (site, season, year)" else "Environment (site), if the file has several", cl,
                if (!is.null(e)) e$env %||% "" else g$env, optional = !need_env),
    role_select(paste0(p, "_block"), row_label(design), cl, e$block %||% g$block),
    if (pb_needs_column(design)) role_select(paste0(p, "_col"), "Column", cl, e$column %||% guess_col(cl, role_rx[["column"]])),
    if (pb_needs_rep(design)) role_select(paste0(p, "_rep"), "Replicate", cl, e$rep %||% guess_col(cl, "^rep|^ซ้ำ")))
}
output$sea_vars <- renderUI(raw_vars_ui("sea", sea_dat(), "RCB"))

observeEvent(input$go_sea, {
  if (!is.null(m <- roles_missing("sea", 4, c("trait", "geno", "block")))) { rv$sea <- NULL; rv$sea_err <- m; return() }
  d <- sea_dat()$d
  anova <- identical(input$sea_method, "anova")
  r <- run_safe(withProgress(message = if (anova) "Computing the analysis of variance" else "Fitting the mixed models", value = 0.4,
    if (anova) pb_sea_anova(d, input$sea_trait, input$sea_geno, input$sea_block, env = input$sea_env)
    else pb_sea(d, input$sea_trait, input$sea_geno, "RCB", input$sea_block, env = input$sea_env, random = input$sea_random == "random")))
  rv$sea <- r$res; rv$sea_err <- r$err; rv$sea_set <- settings_of("sea"); rv$sea_name <- sea_dat()$name; rv$sea_check <- sea_check(); rv$sea_th <- run_has_thai("sea", sea_dat()$d)
})
output$sea_msg <- msg_ui("sea", "Run single-environment analysis")
track_stale("sea", "sea")
sea_check <- check_server("sea", sea_dat)

# texts with one value per trait: "Yield: A; Height: B", or only the value when there is one trait
per_trait <- function(trait, text) if (length(unique(trait)) < 2) paste(text, collapse = ", ") else paste(paste0(trait, ": ", text), collapse = "; ")
# the row with the highest mean of each trait
top_rows <- function(m) do.call(rbind, lapply(unique(m$Trait), function(t) { x <- m[m$Trait == t, ]; x[which.max(x$Mean), ] }))
best_text <- function(m) { b <- top_rows(m); per_trait(b$Trait, sprintf("%s (%s%s)", b$Genotype, vapply(b$Mean, fmt_n, ""), if (is.null(b$Environment)) "" else paste0(", ", b$Environment))) }
# notes under the tables of the mixed models, for this screen and the multi-environment screen
h2_note <- "Heritability: the usual formula (Methods page), which assumes a balanced trial. Heritability (Cullis): 1 - mean variance of a difference of two BLUPs / (2 x genotype variance) (Cullis et al. 2006); the two agree for balanced data, use Cullis when plots are missing."
f_note <- "Wald F test with Satterthwaite degrees of freedom (Fai & Cornelius 1996); for balanced data it is the F test of the analysis of variance. PBTools does not give it."
sea_thai <- function(r) {
  s <- r$summary; n_env <- if (is.null(s$Environment)) 1 else length(unique(s$Environment))
  g <- col_lab("sea", "geno", "พันธุ์"); e <- col_lab("sea", "env", "สถานที่"); b <- col_lab("sea", "block", "บล็อก")
  if (identical(r$method, "anova")) {
    m <- r$means; sig <- sum(s$`P (genotype)` < 0.05, na.rm = TRUE)
    return(sprintf("วิเคราะห์ %s ด้วยการวิเคราะห์ความแปรปรวนแบบมาตรฐาน (RCBD, %s และ %s เป็น fixed effect) %s แตกต่างกันอย่างมีนัยสำคัญ (F test, p < 0.05) %d จาก %d %s; ค่าสัมประสิทธิ์ความแปรผัน (CV) อยู่ระหว่าง %.1f%% ถึง %.1f%%%s ค่าเฉลี่ยสูงสุดคือ %s ใช้แท็บ Mean comparison เพื่อเปรียบเทียบ %s",
            paste(unique(s$Trait), collapse = ", "), b, g, g, sig, nrow(s), if (n_env > 1) paste0(e, "/ลักษณะ") else "ลักษณะ", min(s$`CV (%)`), max(s$`CV (%)`),
            if (max(s$`CV (%)`) > 20) " (CV เกิน 20% ความแม่นยำของการทดลองค่อนข้างต่ำ)" else "",
            best_text(m), g))
  }
  if (isTRUE(r$random)) {
    sig <- sum(s$`LRT p-value` < 0.05, na.rm = TRUE)
    sprintf("วิเคราะห์ %s ด้วย linear mixed model แผนการทดลองแบบ %s โดยให้ %s เป็น random effect ความแปรปรวนทางพันธุกรรมมีนัยสำคัญ (likelihood ratio test, p < 0.05) %d จาก %d %s ค่าอัตราพันธุกรรม (heritability) อยู่ระหว่าง %.2f ถึง %.2f",
            paste(unique(s$Trait), collapse = ", "), pb_designs[[r$design]], g, sig, nrow(s), if (n_env > 1) paste0(e, "/ลักษณะ") else "ลักษณะ", min(s$Heritability), max(s$Heritability))
  } else {
    m <- r$means; sed <- tapply(s$`Average SED`, factor(s$Trait, unique(s$Trait)), mean)
    sprintf("วิเคราะห์ %s ด้วย linear mixed model แผนการทดลองแบบ %s โดยให้ %s เป็น fixed effect %s แตกต่างกันอย่างมีนัยสำคัญ (F test, p < 0.05) %d จาก %d %s ได้ค่าเฉลี่ยปรับแล้ว (BLUE) ของ %d %s ค่าเฉลี่ยสูงสุดคือ %s ค่า SED เฉลี่ย %s ใช้แท็บ Mean comparison เพื่อเปรียบเทียบ %s",
            paste(unique(s$Trait), collapse = ", "), pb_designs[[r$design]], g, g, sum(r$ftest$`Pr(>F)` < 0.05, na.rm = TRUE), nrow(s), if (n_env > 1) paste0(e, "/ลักษณะ") else "ลักษณะ", length(unique(m$Genotype)), g, best_text(m),
            per_trait(names(sed), vapply(sed, fmt_n, "")), g)
  }
}
output$sea_results <- renderUI({
  r <- rv$sea; req(r)
  s <- r$summary
  tagList(
    if (length(rv$sea_check$problems)) check_box(rv$sea_check),
    missing_box(r$missing),
    result_card("สรุปผล (ภาษาไทย)", p(lang = "th", sea_thai(r)), p(lang = "th", class = "text-muted small mb-0", "สรุปนี้สร้างจากโปรแกรม ควรอ่านร่วมกับบริบทของการทดลอง"), copy = "cp_sea_th", copy_label = "คัดลอก"),
    result_card("Descriptive statistics", html_table(fmt_df(r$descriptive)), copy = "cp_sea_desc",
      p(class = "text-muted small mb-0", "Raw data of each trait, by environment, as PBTools (DescriptiveStatistics).")),
    result_card("Summary by environment", html_table(fmt_df(s)), copy = "cp_sea_sum",
      if (identical(r$method, "anova")) p(class = "text-muted small mb-0", "CV = sqrt(error mean square) / grand mean x 100. LSD (5%) = t(0.975, error df) x average SED; with missing plots the SED differs between pairs.")
      else if (isTRUE(r$random)) p(class = "text-muted small mb-0", h2_note)),
    if (!is.null(r$anova)) result_card("Analysis of variance", html_table(fmt_df(r$anova)), copy = "cp_sea_aov",
      p(class = "text-muted small mb-0", "RCBD, blocks and genotypes fixed (stats::lm, sequential sums of squares: block first).")),
    result_card(if (isTRUE(r$random)) "Predicted genotype values (BLUPs)" else if (identical(r$method, "anova")) "Genotype means and SE" else "Adjusted genotype means (BLUEs) and SE", html_table(fmt_df(r$means)), copy = "cp_sea_means"),
    if (!is.null(r$ftest)) result_card("F test of the genotypes", html_table(fmt_df(r$ftest)), copy = "cp_sea_f", p(class = "text-muted small mb-0", f_note)),
    if (!is.null(r$varcomp)) result_card("Variance components", html_table(fmt_df(r$varcomp)), copy = "cp_sea_vc"),
    if (!is.null(r$lrt)) result_card("Likelihood ratio test of the genotype variance", html_table(fmt_df(r$lrt)),
      p(class = "text-muted small mb-0", "REML fits with and without the genotype term, as PBTools (lme4 anova, refit = FALSE). P: a variance cannot be below 0, so the p-value is half that of the chi-square test with 1 df (Self & Liang 1987; Stram & Lee 1994). P (chi-square) is the value of PBTools.")),
    result_card("Model", tags$pre(class = "small mb-0", paste(names(r$formulas), r$formulas, sep = ":  ", collapse = "\n"))))
})
copy_btn("cp_sea_th", function() sea_thai(rv$sea), "summary")
copy_btn("cp_sea_desc", function() tsv(fmt_df(rv$sea$descriptive)), "descriptive statistics")
copy_btn("cp_sea_sum", function() tsv(fmt_df(rv$sea$summary)), "summary table")
copy_btn("cp_sea_means", function() tsv(fmt_df(rv$sea$means)), "means")
copy_btn("cp_sea_aov", function() tsv(fmt_df(rv$sea$anova)), "ANOVA table")
copy_btn("cp_sea_f", function() tsv(fmt_df(rv$sea$ftest)), "F test")
copy_btn("cp_sea_vc", function() tsv(fmt_df(rv$sea$varcomp)), "variance components")

sea_pw <- pw_server("sea", reactive(rv$sea), reactive(rv$sea_set$sea_geno))   # the column of the last run, not the picker

sea_keys <- reactive({ m <- rv$sea$means; req(m); unique(if (!is.null(m$Environment)) paste(m$Trait, "|", m$Environment) else m$Trait) })
output$sea_plot_pick <- renderUI(if (length(sea_keys()) > 1) selectInput("sea_plot_key", "Trait / environment", sea_keys()))
sea_plot_obj <- reactive({
  r <- rv$sea; m <- r$means; req(m)
  k <- input$sea_plot_key; if (is.null(k) || !k %in% sea_keys()) k <- sea_keys()[1]
  key <- if (!is.null(m$Environment)) paste(m$Trait, "|", m$Environment) else m$Trait
  if (identical(input$sea_plot_style, "vc")) {
    validate(need(!is.null(r$varcomp), "Variance components come from the mixed model: choose Mixed model in step 1 and run again."))
    return(varcomp_plot(r$varcomp, "Variance components"))
  }
  m <- m[key == k, ]
  xlab <- if (isTRUE(r$random)) "Predicted value (BLUP)" else if (identical(r$method, "anova")) "Mean" else "Adjusted mean (BLUE)"
  if (!identical(input$sea_plot_style, "bar")) {
    mk <- c(k, paste(k, "| 1")); x <- sea_pw()
    lt <- if (!is.null(x$letters)) x$letters[x$letters$Model %in% mk, ]
    mod <- r$models[[intersect(mk, names(r$models))[1] %||% ""]]
    return(means_dot_plot(m, lt, xlab, k, input$sea_err %||% "se", if (identical(input$sea_err, "ci")) ci_mult(mod, rv$sea_set$sea_geno, m$Genotype), method = x$type))
  }
  m$Genotype <- factor(m$Genotype, levels = m$Genotype[order(m$Mean)])
  p <- ggplot2::ggplot(m, ggplot2::aes(Genotype, Mean)) + ggplot2::geom_col(fill = brand[["main"]], alpha = .85, width = .7) + ggplot2::coord_flip() +
    ggplot2::labs(x = NULL, y = if (isTRUE(r$random)) "Predicted value (BLUP)" else if (identical(r$method, "anova")) "Mean" else "Adjusted mean (BLUE)", title = k) + ggplot2::theme_minimal(base_size = 13)
  if (!is.null(m$SE)) p <- p + ggplot2::geom_errorbar(ggplot2::aes(ymin = Mean - SE, ymax = Mean + SE), width = .3, colour = "grey30")
  p
})
live_server("sea", sea_plot_obj)
sea_diag_fn <- diag_server("sea", reactive(rv$sea))
output$sea_data <- renderUI(data_preview_ui(sea_dat()$d))

sea_tables <- function() { r <- rv$sea; req(r); x <- sea_pw()
  Filter(Negate(is.null), list(`Descriptive statistics` = r$descriptive, Summary = r$summary, ANOVA = r$anova, Means = r$means, `Variance components` = r$varcomp, LRT = r$lrt, `F test` = r$ftest, SED = r$sed,
                               `Pairwise comparisons` = x$table, `Letter groups` = x$letters, `Comparison statistics` = x$stats)) }
output$dl_sea_xlsx <- downloadHandler("pbtools_single_environment.xlsx", function(file) write_xlsx_tables(sea_tables(), file))
output$dl_sea_doc <- downloadHandler("pbtools_single_environment_report.doc", function(file) {
  r <- rv$sea; req(r)
  make_report(file, "Single-environment analysis", rv$sea_name, rv$sea_set, paste0(method_text("sea", r), compare_text(sea_pw(), r$random, mixed = !identical(r$method, "anova"))), sea_tables(),
              summary = sub(" ใช้แท็บ Mean comparison .*$", "", sea_thai(r)), warnings = run_warnings("sea", sea_pw()),
              plot = tryCatch(with_font("sea", sea_plot_obj()), error = function(e) NULL), diag = sea_diag_fn,
              pkgs = c(if (!identical(r$method, "anova")) "lme4", if (!isTRUE(r$random)) "emmeans", compare_pkgs(sea_pw())))
})
