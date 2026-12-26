# Headless test of the app's server logic (native R). Run from anywhere: Rscript prototype/tests/test_server.R
# (run scripts/build_app.R first so that prototype/app/engine exists)
# Without an argument every part runs; with "screens", "gxe", "plots" or "data" only that part, so that the parts can
# run at the same time.
part <- commandArgs(TRUE); run <- function(p) !length(part) || p %in% part
stopifnot(all(part %in% c("screens", "gxe", "plots", "data")))
here <- dirname(normalizePath(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))))
setwd(file.path(here, "..", "app"))
suppressMessages(library(shiny))
app <- source("app.R")$value
# height and width in pixels of a PNG file, from its IHDR header (no png package needed)
png_dim <- function(path) { b <- readBin(path, "raw", 24); be <- function(x) sum(as.integer(x) * 256^(3:0)); c(be(b[21:24]), be(b[17:20])) }
check <- function(cond, msg) if (!isTRUE(cond)) stop("FAILED: ", msg, call. = FALSE) else cat("ok  ", msg, "\n")
html <- function(x) paste(as.character(x$html), collapse = "")
doc_text <- function(path) {
  x <- readLines(path, warn = FALSE); i <- grep("^Content-Location: file:///C:/pbtools/report.htm", x)
  body <- x[(i + 2):length(x)]; body <- body[seq_len(which(body == "")[1] - 1)]
  rawToChar(jsonlite::base64_dec(paste(body, collapse = "")))
}

testServer(app, {
  n <- 0; go <- function(id, ...) { n <<- n + 1; args <- list(...); args[[id]] <- n; do.call(session$setInputs, args) }

  if (run("screens")) {
  # ---- single environment: RCB, 11 sites ----
  session$setInputs(sea_src = "ex", sea_example = "rcb11", sea_method = "mixed")
  check(grepl("No results|ยังไม่มีผล", html(output$sea_msg)), "single env: empty state before the first run")
  go("go_sea", sea_trait = "Yield", sea_geno = "Genotype", sea_env = "Env", sea_block = "Block", sea_random = "random")
  r <- rv$sea
  check(is.null(rv$sea_err) && nrow(r$summary) == 11, "single env random: 11 environments")
  check(abs(r$summary$Heritability[r$summary$Environment == "E2"] - 0.95) < 0.01, "single env random: heritability E2 = 0.95 (PBTools)")
  check(grepl("Heritability", html(output$sea_results)) && grepl("result-card", html(output$sea_results)), "single env: heritability and result cards")
  check(grepl("<strong>495</strong>\\s*rows", html(output$sea_data)) && lengths(gregexpr("<tr", html(output$sea_data))) == 496, "single env: Data tab lists every row")
  ds <- r$descriptive[r$descriptive$Environment == "E1", ]
  check(nrow(r$descriptive) == 11 && ds$`N non-missing` == 45 && abs(ds$Mean - 2403.838) < 0.001 && grepl("Descriptive statistics", html(output$sea_results)),
        "single env: descriptive statistics by environment (PBTools: E1 n = 45)")
  go("go_sea", sea_random = "fixed")
  check(!is.null(rv$sea$models) && length(rv$sea$models) == 11, "single env fixed: one model per environment for the comparisons")
  session$setInputs(sea_pw_type = "Tukey", sea_pw_alpha = "0.05", sea_pw_all = FALSE, sea_pw_control = character())
  go("go_sea_pw")
  check(grepl("Letter groups", html(output$sea_pw_out)) && grepl("Tukey comparisons", html(output$sea_pw_out)), "Tukey: letters and significant pairs")
  check(grepl("sea_pw_key", html(output$sea_pw_pick)) && !grepl("Yield | E2", html(output$sea_pw_out), fixed = TRUE), "Tukey: one environment shown at a time")
  session$setInputs(sea_pw_key = "__all__")
  check(grepl("Yield | E2", html(output$sea_pw_out), fixed = TRUE), "Tukey: all environments on request")
  session$setInputs(sea_pw_key = "Yield | E2")
  check(grepl("GEN", html(output$sea_pw_out)) && !grepl("Yield | E1<", html(output$sea_pw_out), fixed = TRUE), "Tukey: environment E2 chosen")
  check(nrow(r2 <- rv$sea$ftest) == 11 && grepl("F test of the genotypes", html(output$sea_results)) && grepl(sprintf("%d จาก 11", sum(r2$`Pr(>F)` < 0.05)), sea_thai(rv$sea)), "single env fixed: F test of the genotypes, also in the Thai summary")
  session$setInputs(sea_err = "ci"); check(!is.null(output$sea_plot) && all(ci_mult(rv$sea$models[[1]], "Genotype", c("GEN1", "GEN2")) > 1.97), "plot of the means: intervals with t"); session$setInputs(sea_err = "se")
  session$setInputs(sea_pw_type = "Dunnett", sea_pw_control = "GEN1"); go("go_sea_pw")
  check(grepl("Dunnett comparisons", html(output$sea_pw_out)), "Dunnett against GEN1")
  check(!is.null(output$sea_plot) && !is.null(output$sea_diag), "single env: plot and residual checks render")
  html_doc <- doc_text(output$dl_sea_doc)
  check(grepl("Dunnett's test against GEN1 at alpha = 0.05", html_doc, fixed = TRUE) || grepl("Dunnett&#39;s test against GEN1 at alpha = 0.05", html_doc, fixed = TRUE), "Word report: Dunnett, its control and alpha")
  check(grepl("emmeans [0-9.]+ .approximate Dunnett", html_doc) && !grepl("multcomp", html_doc) && !grepl("likelihood ratio", html_doc), "Word report: names the package used, and no test that was not made")
  check(grepl("สรุปผล (Summary)", html_doc, fixed = TRUE) && !grepl("ใช้แท็บ", html_doc), "Word report: Thai summary")
  check(grepl("Single-environment analysis", html_doc) && grepl("lme4", html_doc) && grepl("GEN1", html_doc), "single env: Word report")
  check(file.exists(output$dl_sea_xlsx), "single env: Excel file")
  session$setInputs(sea_random = "random")
  check(grepl("settings have changed|การตั้งค่าเปลี่ยนไป", html(output$sea_msg)), "single env: changed settings are flagged")

  # ---- exact (multcomp) comparisons and a single site ----
  session$setInputs(sea_example = "rcb2")
  go("go_sea", sea_trait = c("Y1", "Y2"), sea_geno = "Gen", sea_env = "", sea_block = "Blk", sea_random = "fixed")
  check(is.null(rv$sea_err) && is.null(rv$sea$summary$Environment) && nrow(rv$sea$summary) == 2, "single env: one site (no environment column), two traits")
  check(grepl("ให้ Gen เป็น fixed", sea_thai(rv$sea)) && !grepl("พันธุ์", sea_thai(rv$sea)), "Thai summary names the genotype column of the data")
  session$setInputs(sea_pw_type = "Tukey", sea_pw_exact = TRUE, sea_pw_all = TRUE); go("go_sea_pw")
  check(grepl("Tukey comparisons", html(output$sea_pw_out)), "Tukey with the PBTools (multcomp) intervals")
  check(grepl("too narrow", html(output$sea_pw_out)) && grepl("too narrow", doc_text(output$dl_sea_doc)), "PBTools intervals of a mixed model: warning on the screen and in the report")
  t0 <- Sys.time(); session$setInputs(sea_example = "rcb11"); go("go_sea", sea_trait = "Yield", sea_geno = "Genotype", sea_env = "Env", sea_block = "Block", sea_random = "fixed")
  session$setInputs(sea_pw_exact = FALSE); go("go_sea_pw")
  check(as.numeric(Sys.time() - t0, units = "secs") < 30, "single env 11 sites + Tukey (emmeans) in under 30 s")

  # ---- multi-environment ----
  session$setInputs(met_src = "ex", met_example = "rcb11", met_design = "RCB", met_method = "mixed", met_stage = "one")
  go("go_met", met_trait = "Yield", met_geno = "Genotype", met_env = "Env", met_block = "Block", met_random = "random")
  check(is.null(rv$met_err) && !is.na(rv$met$info$Heritability), paste("one-stage random: heritability across sites", rv$met_err))
  check(grepl("Genotype x Environment", html(output$met_results)) && !grepl("key-stat", html(output$met_results)), "one-stage: GxE test in the results, no key-number cards")
  check(nrow(rv$met$descriptive) == 1 && rv$met$descriptive$`N non-missing` == 495 && grepl("Descriptive statistics", html(output$met_results)),
        "one-stage: descriptive statistics of all plots (n = 495)")
  check(grepl("s2ge / e", doc_text(output$dl_met_doc), fixed = TRUE) && !is.na(rv$met$info$`Heritability (Cullis)`), "one-stage: the report gives the heritability formula with GxE")
  session$setInputs(met_method = "mixed", met_stage = "two", met_weight = "none")
  go("go_met", met_random = "fixed")
  check(is.null(rv$met_err) && nrow(rv$met$stage1) == 165, paste("two-stage from plot data: 165 stage-1 means", rv$met_err))
  check(rv$met$geno$Trait[1] == "Yield" && identical(names(rv$met$models), "Yield") && rv$met$descriptive$Trait == "Yield" && grepl("วิเคราะห์ Yield หลายสถานที่", met_thai(rv$met)), "two-stage: results name the trait")
  check(grepl("สองขั้นตอน", html(output$met_results)), "two-stage fixed: results and Thai summary render (no GxE test)")
  session$setInputs(met_pw_type = "Tukey", met_pw_alpha = "0.05", met_pw_all = TRUE); go("go_met_pw")
  check(grepl("Tukey comparisons", html(output$met_pw_out)), "two-stage: Tukey comparison")
  check(grepl("F test", met_thai(rv$met)) && "F test" %in% names(met_tables()) && grepl("Satterthwaite", doc_text(output$dl_met_doc)), "two-stage fixed: F test of the genotypes; the report names the degrees of freedom")
  session$setInputs(met_weight = "gxe")
  go("go_met", met_random = "random")
  check(is.null(rv$met_err) && !grepl("ไม่ควรใช้ค่าอัตราพันธุกรรม|ระวังการจัดอันดับ", html(output$met_results)) && rv$met$info$Heritability < 0.2, paste("two-stage random, weights with GxE: heritability, no warning", rv$met_err))
  check(grepl("Paule", doc_text(output$dl_met_doc)) && "Genotype:Env" %in% rv$met$varcomp$Group, "two-stage, weights with GxE: Word report and variances")
  session$setInputs(met_weight = "stderr")
  go("go_met", met_random = "random")
  check(grepl("ระวังการจัดอันดับพันธุ์", html(output$met_results)), "two-stage weighted 1/SE^2: warning about the ranking")
  check(is.null(rv$met_err) && grepl("1/SE", html(output$met_results)), paste("two-stage random, weighted 1/SE^2", rv$met_err))
  check(grepl("ไม่ควรใช้ค่าอัตราพันธุกรรม", html(output$met_results)) && grepl("ไม่รายงานอัตราพันธุกรรม", html(output$met_results)), "two-stage weighted random: warning about H2")
  w <- doc_text(output$dl_met_doc); check(grepl("Multi-environment analysis", w), "multi-environment: Word report")
  check(grepl("Warnings", w) && grepl("ระวังการจัดอันดับพันธุ์", w) && grepl("ไม่ควรใช้ค่าอัตราพันธุกรรม", w), "Word report: the warnings on the weights 1/SE^2")
  check(!grepl("Tukey|No multiple comparison", w) && !grepl("env_random", w), "Word report: nothing on comparisons of BLUPs or on the ANOVA settings")


  go("go_sea_pw", sea_pw_type = "DMRT"); check(grepl("Standard ANOVA", html(output$sea_pw_out)), "DMRT with a mixed model: clear message")
  session$setInputs(sea_pw_type = "Tukey")

  # ---- single environment: standard ANOVA ----
  session$setInputs(sea_src = "ex", sea_example = "rcb2")
  go("go_sea", sea_method = "anova", sea_trait = c("Y1", "Y2"), sea_geno = "Gen", sea_env = "Site", sea_block = "Blk")
  a <- rv$sea$anova; ref <- anova(lm(Y1 ~ factor(Blk) + factor(Gen), data = subset(read.csv("examples/rcb_2sites.csv"), Site == "Env1")))
  check(is.null(rv$sea_err) && isTRUE(all.equal(a$`F value`[2], ref$`F value`[2])), paste("standard ANOVA: genotype F test equals aov", rv$sea_err))
  check(grepl("Analysis of variance", html(output$sea_results)) && grepl("CV", html(output$sea_results)), "standard ANOVA: table and CV shown")
  go("go_sea_pw", sea_pw_type = "Tukey", sea_pw_alpha = "0.05", sea_pw_exact = FALSE)
  check(!is.null(sea_pw()$letters), "standard ANOVA: Tukey letters (numeric genotype codes)")
  go("go_sea_pw", sea_pw_type = "DMRT"); check(grepl("Duncan", html(output$sea_pw_out)) && nrow(sea_pw()$letters) == 32, "standard ANOVA: DMRT letters")
  go("go_sea_pw", sea_pw_type = "LSD"); check(grepl("Fisher", html(output$sea_pw_out)), "standard ANOVA: LSD letters")
  check(grepl("agricolae", doc_text(output$dl_sea_doc)), "DMRT / LSD: agricolae cited in the report")
  go("go_sea_pw", sea_pw_type = "DMRT", sea_pw_alpha = "0.01"); w <- doc_text(output$dl_sea_doc)
  check(grepl("Duncan[^.]*multiple range test at alpha = 0.01", w) && !grepl("Tukey|Dunnett", w), "Word report: DMRT and its alpha, not Tukey or Dunnett")
  set1 <- settings_table(rv$sea_set, "x")$Setting; check("method" %in% set1 && !"random" %in% set1, "Word report: no settings of the method that was not used")
  go("go_sea"); check(is.null(sea_pw()) && grepl("No multiple comparison of the means was made", doc_text(output$dl_sea_doc)), "Word report: says when no means were compared")
  go("go_sea_pw", sea_pw_type = "LSD", sea_pw_alpha = "0.05"); go("go_sea", sea_block = ""); check(is.null(rv$sea) && is.null(sea_pw()), "a run that fails clears the comparisons of the run before")
  go("go_sea", sea_block = "Blk")
  session$setInputs(sea_pw_type = "Tukey")
  check(grepl("standard analysis of variance", doc_text(output$dl_sea_doc)), "standard ANOVA: Word report")
  session$setInputs(sea_method = "mixed")

  # ---- multi-environment: combined ANOVA ----
  session$setInputs(met_src = "ex", met_example = "rcb11", met_method = "anova", met_env_random = "random")
  go("go_met", met_trait = "Yield", met_geno = "Genotype", met_env = "Env", met_block = "Block")
  a <- rv$met$anova
  check(is.null(rv$met_err) && isTRUE(all.equal(a$`F value`[a$Source == "Genotype"], 2183921.2 / 2088951.79, tolerance = 1e-6)),
        paste("combined ANOVA: genotype tested against GxE (as aov with Error strata)", rv$met_err))
  check(grepl("Bartlett", html(output$met_results)) && grepl("Combined analysis of variance", html(output$met_results)), "combined ANOVA: tables shown")
  go("go_met_pw", met_pw_type = "Tukey", met_pw_alpha = "0.05", met_pw_exact = FALSE)
  check(!is.null(met_pw()$letters), "combined ANOVA: Tukey letters")
  go("go_met_pw", met_geno = "Block"); check(nrow(met_pw()$letters) == 15, "combined ANOVA: Compare means uses the genotype column of the run")
  session$setInputs(met_geno = "Genotype")
  go("go_met_pw", met_pw_type = "DMRT"); check(abs(sea <- met_pw()$stats$`Error mean square` - 2088951.79 / 3) < 1, "combined ANOVA: DMRT with the GxE mean square")
  session$setInputs(met_pw_type = "Tukey")
  check(grepl("Gomez", doc_text(output$dl_met_doc)), "combined ANOVA: Word report")
  session$setInputs(met_env_random = "fixed"); go("go_met")
  check(rv$met$anova$`Tested against`[rv$met$anova$Source == "Genotype"] == "Pooled error", "combined ANOVA: environments fixed")

  }
  if (run("gxe")) {
  # ---- GxE ----
  ui_html <- as.character(gxe_ui)
  check(all(vapply(c("Stability", "Multivariate biplots", "Modern BLUP &amp; multi-trait selection"), function(h) grepl(sprintf("radio-group-title\">%s<", h), ui_html), NA)), "GxE: methods grouped under three headings")
  # ---- tabs: two sets with the same number open each other's pages ----
  check(length(tabset_ids(ui)) == 5 && !anyDuplicated(tabset_ids(ui)), "tabs: the navigation bar, Info and the three screens have numbers of their own")
  t1 <- tabsetPanel(tabPanel("a", "1")); check(anyDuplicated(tabset_ids(tagList(t1, div(t1)))) > 0, "tabs: a repeated number is found")
  # ---- reading of the GGE biplot: with and without GxE ----
  yes <- unlist(gge_reading(pb_gge(read.csv("examples/rcb_11sites.csv"), "Yield", "Genotype", "Env", "Block")))
  check(any(grepl("G×E มีนัยสำคัญ", yes)) && any(grepl("คู่ที่คล้ายกันที่สุด: E7-E8 (r = 0.93)", yes, fixed = TRUE)), "GGE reading: GxE is significant; the most similar sites are E7 and E8")
  set.seed(5); d0 <- expand.grid(R = 1:2, G = paste0("G", 1:5), E = paste0("E", 1:4)); d0$Y <- 50 + rnorm(40, 0, 3)
  no <- unlist(gge_reading(pb_gge(d0, "Y", "G", "E", "R")))
  check(any(grepl("G×E ไม่มีนัยสำคัญ", no)) && any(grepl("ยังสรุปไม่ได้ว่ามีการสลับลำดับ", no)), "GGE reading: no crossover claimed without GxE")
  check(any(grepl("มีนัยสำคัญ 0 องค์ประกอบ", unlist(ammi_reading(pb_ammi(d0, "Y", "G", "E", "R"))))), "AMMI reading: no significant PC without GxE")
  session$setInputs(gxe_src = "ex", gxe_example = "rcb11", gge_type = "1", gge_scaling = "none", gge_svp = "symmetrical", ammi_type = "2", shukla_pbtools = TRUE)
  for (k in c("fw", "er", "shukla", "stats", "ammi", "gge")) {
    go("go_gxe", gxe_kind = k, gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
    check(is.null(rv$gxe_err) && !is.null(output$gxe_plot), paste("GxE:", k, rv$gxe_err))
    if (k %in% c("ammi", "gge")) check(grepl(if (k == "ammi") "ssiASV" else "mega-environment", html(output$gxe_results)), paste("GxE:", k, "interpretation"))
    if (k == "er") {
      t <- rv$gxe$table
      check(all(t$`Stable (Eberhart-Russell)` == ifelse(t$`p (b1 = 1)` >= 0.05 & t$`p (s2di = 0)` >= 0.05, "yes", "no")) &&
            "Joint regression ANOVA" %in% names(gxe_tables()), "GxE: Eberhart-Russell stable class and joint-regression ANOVA")
      check(grepl("Eberhart and Russell", doc_text(output$dl_gxe_doc)), "GxE: Eberhart-Russell Word report")
    }
  }
  check(grepl("PC1", doc_text(output$dl_gxe_doc)), "GxE: Word report")
  check(grepl("Genotype", readLines(output$tpl_gxe, n = 1)), "template file download")
  f <- readxl::readxl_example("datasets.xls"); session$setInputs(gxe_src = "up", gxe_file = data.frame(name = "x.xls", datapath = f))
  check(nrow(gxe_dat()$d) == 32, "upload: .xls file is read"); session$setInputs(gxe_src = "ex")
  for (ty in 1:10) {
    session$setInputs(gge_type = as.character(ty), gge_env = "E3", gge_gen = "GEN5", gge_gen1 = "GEN1", gge_gen2 = "GEN9")
    check(!is.null(output$gxe_plot$src), paste("GGE biplot view", ty))
  }
  session$setInputs(gge_type = "9"); check(grepl("Genotype 2", html(output$gge_pick)), "GGE: genotype pickers for 'compare two genotypes'")
  session$setInputs(gxe_dim = "j1", gxe_fmt = "png", gxe_dpi = "300")
  dims <- png_dim(output$dl_gxe_plot)
  check(all(abs(dims[2:1] - round(c(8.5, 6.5) / 2.54 * 300)) <= 1), "plot download: journal 1 column at 300 dpi")
  session$setInputs(gxe_fmt = "svg"); check(file.size(output$dl_gxe_plot) > 1000, "plot download: SVG")
  session$setInputs(gxe_dim = "custom", gxe_w = 12, gxe_h = 12, gxe_scale = 1.3, gxe_fmt = "pdf"); check(file.size(output$dl_gxe_plot) > 1000, "plot download: custom size PDF")
  boxes <- function(f) { b <- rawToChar(Filter(function(x) x > 0 && x < 128, readBin(f, "raw", file.size(f)))); m <- regmatches(b, gregexpr("MediaBox \\[0(\\.00)? 0(\\.00)? [0-9.]+", b))[[1]]; as.numeric(sub(".* ", "", m)) }
  check(abs(tail(boxes(output$dl_gxe_plot), 1) - 12 / 2.54 * 72) < 0.5, "plot download: PDF keeps its 12 cm at a larger text size")
  session$setInputs(gxe_fmt = "svg"); sv <- paste(readLines(output$dl_gxe_plot, warn = FALSE), collapse = " ")
  check(abs(as.numeric(sub(".*?<svg[^>]*? width='([0-9.]+)pt'.*", "\\1", sv, perl = TRUE)) - 12 / 2.54 * 72) < 0.5, "plot download: SVG keeps its 12 cm at a larger text size")
  check(grepl("12.0 × 12.0", html(output$gxe_live_badge)), "Live View badge shows the custom size")
  # WAASB / WAASBY and multi-trait selection on the maize example (metan data_ge2)
  session$setInputs(gxe_src = "ex", gxe_example = "maize", wy_live = 50, si_live = 15, waasb_view = "rank", gxe_waasb_higher = TRUE)
  go("go_gxe", gxe_kind = "waasb", gxe_trait = "KW", gxe_geno = "GEN", gxe_env = "ENV", gxe_rep = "REP")
  check(is.null(rv$gxe_err) && grepl("WAASBY", html(output$gxe_results)), paste("WAASB:", rv$gxe_err))
  rd <- reading_text(gxe_reading(rv$gxe)); th <- gxe_thai(rv$gxe)
  check(grepl("GEN", rd) && grepl("ENV", rd) && !grepl("พันธุ์|สถานที่", paste(rd, th)), "GxE Thai text names the genotype and environment columns")
  w50 <- html(output$gxe_waasby); th50 <- html(output$gxe_waasb_th)
  check(grepl("gxe_waasby", html(output$gxe_results)) && grepl("WAASBY", w50), "WAASB: the live table is an output of its own")
  t1 <- waasby_table()$Genotype[1]; session$setInputs(wy_live = 100)
  check(!identical(w50, html(output$gxe_waasby)) && !identical(th50, html(output$gxe_waasb_th)), "WAASB: the live table and summary follow the slider")
  check(waasby_table()$Genotype[1] == rv$gxe$table$Genotype[which.max(rv$gxe$table$Mean)], "WAASBY at 100% mean weight ranks by the mean (live slider)")
  for (v in c("rank", "quad", "pc")) { session$setInputs(waasb_view = v); check(!is.null(output$gxe_plot$src), paste("WAASB plot", v)) }
  session$setInputs(gxe_si = 15, gxe_mt_wy = 50, gxe_mgidi_on = "blup", mt_view = "mgidi")
  go("go_gxe", gxe_kind = "mtsi", gxe_trait = c("KW", "ED", "CD", "NKR", "PH"), gxe_lower = "PH", gxe_geno = "GEN", gxe_env = "ENV", gxe_rep = "REP")
  st <- settings_table(rv$gxe_set, "x"); check(all(c("si", "mt_wy", "mgidi_on", "lower") %in% st$Setting) && !any(c("svp", "scaling", "pbtools") %in% st$Setting), "Word report: settings of MTSI only")
  check(is.null(rv$gxe_err) && length(rv$gxe$mtsi$sel_gen) >= 1 && !is.null(rv$gxe$mgidi), paste("MTSI and MGIDI:", rv$gxe_err))
  for (v in c("mgidi", "mgidi_contri", "mtsi", "mtsi_contri")) { session$setInputs(mt_view = v); check(!is.null(output$gxe_plot$src), paste("multi-trait plot", v)) }
  check(grepl("MGIDI", doc_text(output$dl_gxe_doc)), "multi-trait: Word report")
  go("go_gxe", gxe_kind = "mtsi", gxe_trait = c("KW", "NKE", "TKW", "PH"), gxe_lower = "PH")
  check(grepl("Left out of MGIDI", html(output$gxe_results)), "MGIDI: traits without genetic variance are left out with a note")
  session$setInputs(gxe_example = "rcb11")
  go("go_gxe", gxe_kind = "fw", gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Genotype")
  check(!is.null(rv$gxe_err), "GxE: a wrong choice of columns gives a message, not a crash")
  }
  if (run("plots")) {
  # inputs the plots read, so that this part also runs on its own
  session$setInputs(gge_type = "1", gge_scaling = "none", gge_svp = "symmetrical", ammi_type = "2", shukla_pbtools = TRUE, gxe_waasb_higher = TRUE,
                    sea_pw_exact = FALSE, met_env_random = "random", met_design = "RCB")
  # ---- Methods page (RDstat style) ----
  check(all(vapply(method_topics, function(t) length(topic_refs(t)) > 0, NA)) && grepl("accordion", as.character(methods_topics_ui())), "Methods: every topic has its references; topics in accordions")
  check(grepl("agricolae", as.character(methods_packages_ui())), "Methods: R package table lists agricolae")
  # ---- publication plots ----
  session$setInputs(sea_src = "ex", sea_example = "rcb11", sea_method = "anova", sea_plot_style = "dot", sea_err = "ci")
  go("go_sea", sea_trait = "Yield", sea_geno = "Genotype", sea_env = "Env", sea_block = "Block")
  go("go_sea_pw", sea_pw_type = "DMRT", sea_pw_alpha = "0.05")
  g <- sea_plot_obj(); check(inherits(g, "ggplot") && any(!is.na(g$data$Group)) && grepl("DMRT", g$labels$caption), "dot plot of means with DMRT letters")
  session$setInputs(met_src = "ex", met_example = "rcb11", met_method = "anova", met_plot_type = "heat")
  go("go_met", met_trait = "Yield", met_geno = "Genotype", met_env = "Env", met_block = "Block")
  check(inherits(met_plot_obj(), "ggplot") && !is.null(output$met_plot$src), "G x E heatmap (multi-environment)")
  session$setInputs(met_plot_type = "geno", met_plot_style = "dot", met_err = "se"); check(!is.null(output$met_plot$src), "multi-environment dot plot")
  session$setInputs(gxe_src = "ex", gxe_example = "rcb11", reg_view = "quad")
  for (k in c("fw", "er")) { go("go_gxe", gxe_kind = k, gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
    check(!is.null(output$gxe_plot$src), paste("mean vs. slope four-part plot:", k)) }
  session$setInputs(reg_view = "heat"); check(!is.null(output$gxe_plot$src), "G x E heatmap (GxE screen)")
  # ---- plot style, WAASBY scenarios, variance components ----
  session$setInputs(gxe_plot_theme = "bw", gxe_plot_fsize = "10", gxe_plot_bw = TRUE)
  g <- styled_plot("gxe", gxe_plot_obj); check(inherits(g, "ggplot") && !is.null(output$gxe_plot$src), "plot style: theme, font size, black and white")
  check(!identical(rv$gxe_set, NULL) && identical(settings_of("gxe", stale_extra$gxe), rv$gxe_set), "plot style does not mark the results as changed")
  session$setInputs(gxe_plot_theme = "asis", gxe_plot_fsize = "0", gxe_plot_bw = FALSE)
  session$setInputs(gxe_example = "rcb11", waasb_view = "scen", wy_live = 50, si_live = 15)
  go("go_gxe", gxe_kind = "waasb", gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
  check(!is.null(output$gxe_plot$src), "WAASBY weighting scenarios (metan::wsmp)")
  session$setInputs(sea_src = "ex", sea_example = "rcb11", sea_method = "mixed", sea_random = "random", sea_plot_style = "vc")
  go("go_sea", sea_trait = "Yield", sea_geno = "Genotype", sea_env = "Env", sea_block = "Block")
  check(!is.null(output$sea_plot$src), "variance components (single environment)")
  session$setInputs(met_src = "ex", met_example = "rcb11", met_method = "mixed", met_stage = "one", met_random = "random", met_plot_type = "vc")
  go("go_met", met_trait = "Yield", met_geno = "Genotype", met_env = "Env", met_block = "Block")
  check(!is.null(output$met_plot$src), "variance components (one-stage)")
  # ---- more metan plots ----
  session$setInputs(gxe_src = "ex", gxe_example = "rcb11", ammi_type = "eigen", gxe_dim = "std", gxe_fmt = "png")
  go("go_gxe", gxe_kind = "ammi", gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
  check(!is.null(output$gxe_plot$src), "AMMI scree plot"); session$setInputs(ammi_type = "resid"); check(!is.null(output$gxe_plot$src), "AMMI residuals (metan::residual_plots)")
  check(file.size(output$dl_gxe_plot) > 1000, "download of a patchwork plot")
  session$setInputs(waasb_view = "blup")
  go("go_gxe", gxe_kind = "waasb", gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
  for (v in c("blup", "eigen", "resid")) { session$setInputs(waasb_view = v); check(!is.null(output$gxe_plot$src), paste("WAASB plot", v)) }
  session$setInputs(gxe_fmt = "pdf"); check(file.size(output$dl_gxe_plot) > 1000, "download of a recorded base plot (PDF)"); session$setInputs(gxe_fmt = "png")
  session$setInputs(gxe_example = "maize", gxe_si = 15, gxe_mt_wy = 50, gxe_mgidi_on = "blup", mt_view = "corr")
  go("go_gxe", gxe_kind = "mtsi", gxe_trait = c("KW", "ED", "CD", "NKR", "PH"), gxe_lower = "PH", gxe_geno = "GEN", gxe_env = "ENV", gxe_rep = "REP")
  check(!is.null(output$gxe_plot$src), "correlations among traits (metan::corr_plot)")
  check(file.size(output$dl_gxe_plot) > 1000, "download of a GGally matrix")
  session$setInputs(mt_view = "venn"); check(!is.null(output$gxe_plot$src), "Venn of MTSI and MGIDI selections")
  # ---- metan plots in the RBTool look, style options on patchwork and GGally plots ----
  session$setInputs(gxe_plot_theme = "classic", gxe_plot_fsize = "11", gxe_plot_bw = TRUE)
  check(!is.null(output$gxe_plot$src), "style options on a GGally matrix (corr_plot)")
  session$setInputs(gxe_example = "rcb11", ammi_type = "resid")
  go("go_gxe", gxe_kind = "ammi", gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
  check(inherits(styled_plot("gxe", gxe_plot_obj), "patchwork") && !is.null(output$gxe_plot$src), "style options on a patchwork (AMMI residuals)")
  session$setInputs(ammi_type = "2", gxe_plot_theme = "asis", gxe_plot_fsize = "0", gxe_plot_bw = FALSE)
  g <- gxe_plot_obj(); check(isTRUE(g$theme$legend.position == "bottom"), "metan biplot drawn with theme_rbtool")
  }
  if (run("data")) {
  # ---- uploaded files: Thai text, column guesses, data check ----
  tx <- c("สถานที่,ซ้ำ,พันธุ์,ผลผลิต", sprintf("%s,%d,%s,%s", rep(c("ขอนแก่น", "สุรินทร์"), each = 12), rep(1:3, 8), rep(rep(sprintf("IR-%d", 1:4), each = 3), 2),
                                             c("\"3,285.5\"", 500 + ((1:23) * 7) %% 13)))
  up <- function(lines) { f <- tempfile(fileext = ".csv"); writeBin(iconv(paste(lines, collapse = "\r\n"), "UTF-8", "CP874", toRaw = TRUE)[[1]], f); data.frame(name = "thai.csv", datapath = f) }
  session$setInputs(sea_src = "up", sea_file = up(tx), sea_method = "anova")
  v <- html(output$sea_vars); sel <- function(x) grepl(sprintf("<option value=\"%s\" selected", x), v)
  check(sel("พันธุ์") && sel("สถานที่") && sel("ซ้ำ") && sel("ผลผลิต"), "upload: Thai (code page 874) CSV is read and its columns are recognised")
  go("go_sea", sea_trait = character(), sea_geno = "", sea_block = ""); check(grepl("Trait, Genotype, Block", rv$sea_err), "Run without variables names the missing ones")
  go("go_sea", sea_trait = "ผลผลิต", sea_geno = "พันธุ์", sea_env = "สถานที่", sea_block = "ซ้ำ")
  check(is.null(rv$sea_err) && nrow(rv$sea$summary) == 2 && all(rv$sea$summary$`N used` == 12), paste("upload: ANOVA of the Thai file", rv$sea_err))
  check(grepl("ไม่พบปัญหา", html(output$sea_check)), "data check: clean data")
  go("go_sea_pw", sea_pw_type = "Tukey", sea_pw_alpha = "0.05", sea_pw_exact = FALSE, sea_pw_all = TRUE)
  check(setequal(sea_pw()$letters$Genotype, sprintf("IR-%d", 1:4)) && all(sea_pw()$table$`Genotype i` %in% sprintf("IR-%d", 1:4)), "Tukey: genotype names with a hyphen")
  # ---- a corrected file of the same name, and the genotype picker changed after the run ----
  go("go_sea_pw", sea_geno = "ซ้ำ"); check(is.null(sea_pw()$err) && setequal(sea_pw()$letters$Genotype, sprintf("IR-%d", 1:4)), "Compare means uses the genotype column of the run, not the picker")
  session$setInputs(sea_geno = "พันธุ์"); check(!grepl("การตั้งค่าเปลี่ยนไป|settings have changed", html(output$sea_msg)), "same settings and file: results are current")
  session$setInputs(sea_file = up(tx)); check(!grepl("การตั้งค่าเปลี่ยนไป|settings have changed", html(output$sea_msg)), "the same file uploaded again: results are current")
  session$setInputs(sea_file = up(sub("IR-1,5", "IR-1,6", tx))); check(grepl("การตั้งค่าเปลี่ยนไป|settings have changed", html(output$sea_msg)), "a corrected file of the same name: results are flagged")
  check(!grepl("md5", doc_text(output$dl_sea_doc)), "Word report: no checksum in the settings"); session$setInputs(sea_file = up(tx))
  # ---- Thai text in plots ----
  check(thai_font %in% systemfonts::registry_fonts()$family, "plots: the bundled Thai font is registered")
  fam <- function(g) c(g$theme$text$family, unlist(lapply(g$layers, function(l) l$aes_params$family)))
  session$setInputs(sea_plot_style = "dot", sea_err = "se")
  g <- styled_plot("sea", sea_plot_obj); check(identical(unname(fam(g)), rep(thai_font, 2)) && !is.null(output$sea_plot$src), "plots: Thai data use the Thai font, letters too")
  for (f in c("png", "svg", "pdf")) { session$setInputs(sea_fmt = f, sea_dim = "std", sea_dpi = "120")
    w <- character(); withCallingHandlers(z <- file.size(output$dl_sea_plot), warning = function(x) { w <<- c(w, conditionMessage(x)); invokeRestart("muffleWarning") })
    check(z > 5000 && !any(grepl("conversion|font", w)), paste("plots: Thai download without font warnings:", f)) }
  check(!is.null(output$sea_diag), "plots: residual checks with a Thai trait name")
  tm <- read.csv("examples/maize_ge2.csv"); tm$GEN <- paste("กข", tm$GEN); names(tm)[names(tm) == "KW"] <- "ผลผลิต"
  f <- tempfile(fileext = ".csv"); write.csv(tm, f, row.names = FALSE, fileEncoding = "UTF-8")
  session$setInputs(gxe_src = "up", gxe_file = data.frame(name = "m.csv", datapath = f), gge_type = "2", gge_scaling = "none", gge_svp = "symmetrical", gge_repel = TRUE,
                    ammi_type = "2", shukla_pbtools = FALSE, reg_view = "quad", mt_view = "corr", gxe_si = 15, gxe_mt_wy = 50, gxe_mgidi_on = "blup")
  for (k in c("er", "ammi", "gge", "mtsi")) {
    go("go_gxe", gxe_kind = k, gxe_trait = if (k == "mtsi") c("ผลผลิต", "ED", "PH") else "ผลผลิต", gxe_geno = "GEN", gxe_env = "ENV", gxe_rep = "REP")
    check(is.null(rv$gxe_err) && !is.null(output$gxe_plot$src), paste("plots: Thai names in GxE:", k, rv$gxe_err)) }
  session$setInputs(ammi_type = "resid"); go("go_gxe", gxe_kind = "ammi", gxe_trait = "ผลผลิต"); check(!is.null(output$gxe_plot$src), "plots: Thai font on a patchwork")
  session$setInputs(gxe_src = "ex", gxe_example = "rcb11"); go("go_gxe", gxe_kind = "fw", gxe_trait = "Yield", gxe_geno = "Genotype", gxe_env = "Env", gxe_rep = "Block")
  check(!isTRUE(rv$gxe_th) && !thai_font %in% fam(styled_plot("gxe", gxe_plot_obj)), "plots: data without Thai keep their font")
  bad <- tx; bad[3] <- sub(",[0-9]+$", ",510*", bad[3]); bad[4] <- sub("IR-1", "ir-1", bad[4]); session$setInputs(sea_file = up(c(bad, tx[25])))
  k <- html(output$sea_check)
  check(grepl("แถวที่ 3", k) && grepl("510\\*", k) && grepl("ir-1", k) && grepl("บล็อกเดิม", k), "data check: text cell, spelling and repeated plot are listed")
  go("go_sea"); check(grepl("ควรตรวจข้อมูลก่อน", html(output$sea_results)), "data check: warnings repeated above the results")
  session$setInputs(gxe_src = "up", gxe_kind = "fw", gxe_file = up(tx[-(2:4)]), gxe_trait = "ผลผลิต", gxe_geno = "พันธุ์", gxe_env = "สถานที่", gxe_rep = "ซ้ำ")
  check(grepl("IR-1 ที่ ขอนแก่น", html(output$gxe_check)), "data check: the missing genotype x environment cell is named")
  # ---- several traits: one text per trait ----
  s2 <- read.csv("examples/maize_ge2.csv"); s2$Big <- s2$KW * 100
  csv <- function(d) { f <- tempfile(fileext = ".csv"); write.csv(d, f, row.names = FALSE, na = ""); data.frame(name = "t.csv", datapath = f) }
  session$setInputs(met_src = "up", met_file = csv(s2))
  go("go_met", met_method = "mixed", met_stage = "one", met_trait = c("PH", "Big"), met_geno = "GEN", met_env = "ENV", met_block = "REP", met_design = "RCB", met_random = "fixed")
  check(is.null(rv$met_err) && grepl("PH: H[0-9]+ \\(.*; Big: H[0-9]+ \\(", met_thai(rv$met)) && grepl("PH: (ไม่)?มีนัยสำคัญทางสถิติ \\(p .*; Big: ", met_thai(rv$met)),
        paste("several traits: GxE test and best genotype of each trait", rv$met_err))
  session$setInputs(sea_file = csv(s2)); go("go_sea", sea_method = "mixed", sea_trait = c("PH", "Big"), sea_geno = "GEN", sea_env = "ENV", sea_block = "REP", sea_design = "RCB", sea_random = "fixed")
  check(is.null(rv$sea_err) && grepl("สูงสุดคือ PH: H[0-9]+ \\(.*; Big: H[0-9]+ .* SED เฉลี่ย PH: [0-9.,]+; Big: ", sea_thai(rv$sea)), paste("several traits: single-environment summary", rv$sea_err))
  # ---- heatmap of the run, not of the current pickers ----
  session$setInputs(gxe_file = csv(s2), reg_view = "heat"); go("go_gxe", gxe_kind = "fw", gxe_trait = "PH", gxe_geno = "GEN", gxe_env = "ENV", gxe_rep = "REP")
  h1 <- gxe_plot_obj()$data$Mean; session$setInputs(gxe_trait = "KW", gxe_geno = "ENV", gxe_env = "GEN")
  check(identical(h1, gxe_plot_obj()$data$Mean) && abs(mean(h1) - mean(s2$PH)) < 0.01, "heatmap: stays with the analysed variables")
  # ---- no GxE variance ----
  z <- expand.grid(R = 1:3, G = paste0("G", 1:8), E = paste0("E", 1:5)); set.seed(3); gv <- rnorm(8, 0, 4); set.seed(4)
  z$Y <- 50 + gv[as.integer(z$G)] + rnorm(120, 0, 3); z$Z <- 10 + rnorm(8)[as.integer(z$G)] + rnorm(120)
  session$setInputs(gxe_file = csv(z), waasb_view = "rank", wy_live = 50, si_live = 15, gxe_waasb_higher = TRUE)
  go("go_gxe", gxe_kind = "waasb", gxe_trait = "Y", gxe_geno = "G", gxe_env = "E", gxe_rep = "R")
  check(is.null(rv$gxe_err) && !anyNA(waasby_table()$WAASBY) && waasby_table()$Genotype[1] == "G8" && !is.null(output$gxe_plot$src), "no GxE: WAASBY ranks by the mean")
  check(grepl("cannot be ranked", html(output$gxe_results)) && grepl("เป็น 0", html(output$gxe_waasb_th)) && grepl("เป็น 0", html(output$gxe_waasb_read)) && !grepl("จตุภาค IV", html(output$gxe_waasb_read)), "no GxE: said in the notes and the Thai texts")
  session$setInputs(waasb_view = "quad"); e <- tryCatch({ gxe_plot_obj(); "" }, error = conditionMessage); check(grepl("no stability to plot", e), "no GxE: plain message instead of a stability plot")
  session$setInputs(waasb_view = "blup"); check(!is.null(output$gxe_plot$src), "no GxE: BLUP plot")
  for (k in c("stats", "mtsi", "ammi")) { go("go_gxe", gxe_kind = k, gxe_trait = if (k == "mtsi") c("Y", "Z") else "Y"); check(is.null(rv$gxe_err) && nzchar(html(output$gxe_results)), paste("no GxE:", k, rv$gxe_err)) }
  check(grepl("ถ้าลักษณะนี้ค่าต่ำดี", html(output$gxe_results)), "AMMI reading: says that high values are taken as good")
  # ---- a trait missing in one environment ----
  s2$PH[s2$ENV == "A1"] <- NA; session$setInputs(gxe_file = csv(s2)); go("go_gxe", gxe_kind = "mtsi", gxe_trait = c("KW", "PH"), gxe_lower = "PH", gxe_geno = "GEN", gxe_env = "ENV", gxe_rep = "REP")
  check(is.null(rv$gxe_err) && grepl("A1 is left out for all traits", html(output$gxe_results)), paste("MTSI: the environment left out is named", rv$gxe_err))
  g <- guess_roles(data.frame(Block = 1, Genotype = 1, Yield = 1)); check(g$env == "" && g$block == "Block", "column guess: Block is not taken for a location")
  }
})
cat("all server tests passed\n")
