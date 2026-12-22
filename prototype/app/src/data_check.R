# Check of the data before the analysis: what the chosen columns contain, and what looks wrong in them. It only reports;
# the data are never changed. Row numbers count the header as row 1, as a spreadsheet shows them.

# roles: list(trait = , geno = , env = , block = ) of column names ("" or NULL when not chosen).
# complete: "need" when the analysis stops on a missing genotype x environment cell (GxE), "note" when it goes on
# (multi-environment), "no" when environments are analysed one by one.
# Returns list(size = one line, problems = character vector), or NULL while a needed column is not chosen.
check_data <- function(d, roles, complete = c("no", "note", "need")) {
  complete <- match.arg(complete)
  roles <- lapply(roles, function(x) x[!is.na(x) & nzchar(x)])
  if (!length(roles$trait) || !length(roles$geno) || !length(roles$block) || !all(unlist(roles) %in% names(d))) return(NULL)
  if (anyDuplicated(unlist(roles)))
    return(list(size = NULL, problems = sprintf("เลือกคอลัมน์ %s ซ้ำกันในหลายบทบาท", paste(unique(unlist(roles)[duplicated(unlist(roles))]), collapse = ", "))))
  some <- function(x, n = 5) paste0(paste(utils::head(x, n), collapse = ", "), if (length(x) > n) sprintf(" และอีก %d", length(x) - n) else "")
  row_no <- as.integer(rownames(d)) + 1L
  key <- function(k) trimws(as.character(d[[k]]))
  g <- key(roles$geno); b <- key(roles$block); e <- if (length(roles$env)) key(roles$env) else rep("", nrow(d))
  out <- character()

  blank <- which(is.na(g) | is.na(b) | is.na(e))
  if (length(blank)) out <- c(out, sprintf("%d แถวไม่มีชื่อพันธุ์ สถานที่ หรือบล็อก จะไม่ถูกนำไปวิเคราะห์ (แถวที่ %s)", length(blank), some(row_no[blank])))
  for (t in roles$trait) {
    v <- trimws(as.character(d[[t]])); bad <- which(!is.na(v) & nzchar(v) & is.na(pb_num(v)))
    if (length(bad)) out <- c(out, sprintf("%s: %d ค่าไม่ใช่ตัวเลข จะถูกนับเป็นค่าที่หายไป (%s)", t, length(bad), some(sprintf("แถวที่ %d: \"%s\"", row_no[bad], v[bad]), 3)))
  }
  # the multi-trait analyses use only the rows that have every trait
  has <- Reduce(if (complete == "need") `&` else `|`, lapply(roles$trait, function(t) !is.na(pb_num(d[[t]]))))
  ok <- has & !is.na(g) & !is.na(b) & !is.na(e)
  plot_id <- paste(e, b, g, sep = "\r"); dup <- which(ok & duplicated(replace(plot_id, !ok, NA), incomparables = NA))
  if (length(dup)) {
    i <- dup[1]
    out <- c(out, sprintf("%d แถวเป็นพันธุ์เดิมในบล็อกเดิม%s ใน RCBD แต่ละพันธุ์มีได้บล็อกละหนึ่งแปลง ตรวจว่าข้อมูลซ้ำหรือเลือกคอลัมน์บล็อกผิด (เช่น แถวที่ %d: %s บล็อก %s%s)",
                          length(dup), if (length(roles$env)) "ของสถานที่เดิม" else "", row_no[i], g[i], b[i], if (length(roles$env)) paste0(" ", e[i]) else ""))
  }
  for (x in list(list("พันธุ์", g), list("สถานที่", e))) {
    lab <- unique(x[[2]][ok]); s <- split(lab, tolower(gsub("[[:space:]]+", "", lab))); s <- s[lengths(s) > 1]
    if (length(s)) out <- c(out, sprintf("ชื่อ%sต่างกันแค่ตัวพิมพ์หรือช่องว่าง แอปนับเป็นคนละชื่อ: %s", x[[1]], some(vapply(s, function(n) paste0("\"", n, "\"", collapse = " / "), ""), 3)))
  }
  if (complete != "no" && length(roles$env)) {
    tab <- table(g[ok], e[ok]); gap <- which(tab == 0, arr.ind = TRUE)
    if (complete == "need" && ncol(tab) < 3) out <- c(out, sprintf("มี %d สถานที่ การวิเคราะห์หน้านี้ต้องมีอย่างน้อย 3 สถานที่", ncol(tab)))
    one <- if (complete == "need") names(which(tapply(b[ok], e[ok], function(v) length(unique(v))) < 2))
    if (length(one)) out <- c(out, sprintf("มีบล็อก/ซ้ำเดียวใน %s การวิเคราะห์หน้านี้ต้องมีอย่างน้อย 2 ซ้ำ", some(one)))
    if (nrow(gap)) out <- c(out, sprintf("ขาด %d คู่ พันธุ์ × สถานที่ (%s) %s", nrow(gap), some(paste(rownames(tab)[gap[, 1]], "ที่", colnames(tab)[gap[, 2]]), 3),
      if (complete == "need") "การวิเคราะห์หน้านี้ต้องมีทุกพันธุ์ในทุกสถานที่" else "ถ้าขาดหลายคู่ ควรใช้ Mixed model แทน Combined ANOVA"))
  }
  n <- function(x) length(unique(x[ok]))
  list(size = paste(c(sprintf("%d พันธุ์", n(g)), if (length(roles$env)) sprintf("%d สถานที่", n(e)), sprintf("%d บล็อก/ซ้ำ", n(b)), sprintf("%d แปลงที่มีข้อมูล", sum(ok))), collapse = ", "),
       problems = out)
}
check_box <- function(x) {
  if (is.null(x)) return(NULL)
  if (!length(x$problems)) return(div(class = "alert alert-success small py-2 mb-2", lang = "th", icon("circle-check"), " ", x$size, br(), "ไม่พบปัญหาในข้อมูล"))
  div(class = "alert alert-warning small py-2 mb-2", lang = "th", icon("triangle-exclamation"), strong(" ควรตรวจข้อมูลก่อน"),
      if (!is.null(x$size)) tagList(br(), x$size), tags$ul(class = "mb-0 ps-3", lapply(x$problems, tags$li)))
}
