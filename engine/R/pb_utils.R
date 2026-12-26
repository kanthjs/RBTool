# Shared helpers for the analyses. The statistics themselves come from published packages (lme4, emmeans,
# multcomp, nlme, metan); these helpers only prepare data, build the PBTools model formulas and tidy results.

`%||%` <- function(a, b) if (is.null(a)) b else a

pb_designs <- c(RCB = "Randomized complete block (RCB)", Alpha = "Alpha-lattice", RowCol = "Row-column",
                AugRCB = "Augmented RCB", AugLS = "Augmented latin square",
                LatinAlpha = "Latinized alpha-lattice", LatinRowCol = "Latinized row-column")
# which layout columns each design needs besides genotype and block/row
pb_needs_column <- function(design) design %in% c("AugLS", "RowCol", "LatinRowCol")
pb_needs_rep <- function(design) design %in% c("Alpha", "RowCol", "LatinAlpha", "LatinRowCol")

pb_empty <- function(x) is.null(x) || !length(x) || is.na(x[1]) || !nzchar(x[1])
pb_null_if_empty <- function(x) if (pb_empty(x)) NULL else x
pb_num <- function(x) suppressWarnings(as.numeric(as.character(x)))
pb_harmonic <- function(n) { n <- n[n > 0]; 1 / mean(1 / n) }

# Stop with a plain message, before lme4 / lm do with theirs, when a design factor (block, replicate, row, column)
# has a single level: then there is no replication to estimate the error from.
pb_need_levels <- function(d, vars, where = NULL, labels = vars) {
  for (i in seq_along(vars)) if (nlevels(droplevels(factor(d[[vars[i]]]))) < 2)
    stop(sprintf("Column %s has only one level%s, so there is no replication. The analysis needs at least two levels of it (e.g. two blocks or replicates)%s.",
                 labels[i], if (length(where)) paste0(" in environment ", where) else "", if (length(where)) " in every environment" else ""), call. = FALSE)
}

# Stop with a plain message when an RCBD leaves no degrees of freedom for the error, usually because the wrong column
# was chosen as the block (a different value on every plot).
pb_error_df <- function(d, geno, block) nrow(d) + 1 - sum(vapply(c(geno, block), function(v) nlevels(droplevels(factor(d[[v]]))), 0L))
pb_need_error_df <- function(d, geno, block, where = NULL, labels = c(geno, block)) {
  n <- vapply(c(geno, block), function(v) nlevels(droplevels(factor(d[[v]]))), 0L)
  if (pb_error_df(d, geno, block) < 1)
    stop(sprintf("No degrees of freedom are left for the error%s: %d plots, %d levels of %s and %d levels of %s. Check that %s is the block (replicate) column and that the genotypes are replicated.",
                 if (length(where)) paste0(" in environment ", where) else "", nrow(d), n[1], labels[1], n[2], labels[2], labels[2]), call. = FALSE)
}

# Environments without a single value of a trait are left out of its analysis (a trait is often not measured at every
# site); this note names them. Returns character() when every environment has values.
# summary.lm() warns when df.residual was set by hand (pb_combined_anova with empty cells); that is intended here
pb_quiet_df <- function(expr) withCallingHandlers(expr, warning = function(w)
  if (grepl("residual degrees of freedom in object", conditionMessage(w), fixed = TRUE)) invokeRestart("muffleWarning"))

pb_empty_env_notes <- function(data, trait, env) {
  e <- pb_factor(data[[env]]); has <- tapply(!is.na(pb_num(data[[trait]])), e, any)
  gone <- names(has)[!has]
  if (length(gone)) sprintf("%s has no values in %s; left out of the analysis.", trait, paste(gone, collapse = ", ")) else character()
}

# PBTools stops when fewer than 80% of the rows have a value ("Too many missing observations"); the engine
# goes on and returns this note instead (user decision, 2026-11-28).
# `s` is a summary table with Trait, `N read`, `N used` and, per environment, Environment.
pb_missing_notes <- function(s) {
  if (is.null(s) || !nrow(s)) return(character())
  bad <- s$`N used` < 0.8 * s$`N read`
  if (!any(bad)) return(character())
  s <- s[bad, , drop = FALSE]
  where <- if (!is.null(s[["Environment"]])) paste0(" in ", s[["Environment"]]) else ""   # not $, which also takes Environments
  sprintf("%s%s: %d of %d rows (%.0f%%) have no value. PBTools does not analyse data with more than 20%% missing.",
          s$Trait, where, s$`N read` - s$`N used`, s$`N read`, 100 * (1 - s$`N used` / s$`N read`))
}

pb_bind <- function(l) {
  l <- l[!vapply(l, is.null, NA)]
  if (!length(l)) return(NULL)
  out <- do.call(rbind, unname(lapply(l, function(x) { x <- as.data.frame(x); rownames(x) <- NULL; x })))
  rownames(out) <- NULL
  out
}

# Cells read as missing values
pb_na_strings <- c("NA", "", ".", "-", "N/A", "#N/A", "#DIV/0!", "#VALUE!")

pb_read_table <- function(path, name = path) {
  ext <- tolower(tools::file_ext(name))
  sep <- NULL; above <- 0L   # lines above the header
  if (ext %in% c("xlsx", "xls")) {
    d <- as.data.frame(readxl::read_excel(path, na = pb_na_strings, guess_max = 10000, .name_repair = "minimal"))
  } else {
    x <- pb_decode(readBin(path, "raw", file.size(path)))
    x <- strsplit(x, "\r\n|\n|\r")[[1]]
    has_sep <- grepl("^sep=.$", x)   # "sep=;" may stand on the first line of a file for Excel
    head_at <- which(nzchar(trimws(x)) & !has_sep)[1]
    if (is.na(head_at)) stop("The file is empty.", call. = FALSE)
    above <- head_at - 1L
    sep <- if (any(has_sep[seq_len(above)])) substring(x[has_sep][1], 5) else pb_guess_sep(x[head_at])
    x <- x[head_at:length(x)]
    # rows longer than the header (a separator at the end of the data rows) would shift the column names: pad the header
    con <- textConnection(x, encoding = "UTF-8"); n <- utils::count.fields(con, sep = sep, quote = "\"", comment.char = ""); close(con)
    if (!is.na(n[1]) && max(n, na.rm = TRUE) > n[1]) x[1] <- paste0(x[1], strrep(sep, max(n, na.rm = TRUE) - n[1]))
    d <- utils::read.table(text = x, sep = sep, header = TRUE, quote = "\"", fill = TRUE, comment.char = "", check.names = FALSE,
                           na.strings = pb_na_strings, strip.white = TRUE, blank.lines.skip = FALSE,
                           colClasses = "character", row.names = NULL)
  }
  pb_tidy_table(d, decimal_comma = identical(sep, ";"), above = above)
}

# Text of a file as UTF-8. Excel saves "CSV" on a Thai Windows in code page 874 and "Unicode text" in UTF-16. Both are
# decoded here by code point instead of iconv(), whose list of encodings is not the same in the browser (webR).
pb_decode <- function(b) {
  if (length(b) >= 3 && identical(as.integer(b[1:3]), c(239L, 187L, 191L))) b <- b[-(1:3)]
  else if (length(b) >= 2 && as.integer(b[1]) + as.integer(b[2]) == 509L && as.integer(b[1]) %in% c(254L, 255L)) {
    v <- as.integer(b[-(1:2)]); v <- v[seq_len(2 * (length(v) %/% 2))]
    odd <- v[c(TRUE, FALSE)]; even <- v[c(FALSE, TRUE)]
    u <- if (as.integer(b[1]) == 255L) odd + 256L * even else 256L * odd + even
    return(intToUtf8(u[u > 0], allow_surrogate_pairs = TRUE))
  }
  b <- b[b != as.raw(0)]
  x <- rawToChar(b)
  if (validUTF8(x)) { Encoding(x) <- "UTF-8"; return(x) }
  v <- as.integer(b); u <- v
  u[v >= 128L] <- 65533L                                            # replacement character for the unused bytes
  thai <- (v >= 161L & v <= 218L) | (v >= 223L & v <= 251L); u[thai] <- v[thai] - 160L + 3584L   # U+0E01 onwards
  other <- c(`128` = 8364L, `133` = 8230L, `145` = 8216L, `146` = 8217L, `147` = 8220L, `148` = 8221L, `149` = 8226L, `150` = 8211L, `151` = 8212L, `160` = 32L)
  k <- match(v, as.integer(names(other))); u[!is.na(k)] <- other[k[!is.na(k)]]
  intToUtf8(u)
}

# Column separator, from the header line (text in quotes does not count)
pb_guess_sep <- function(header) {
  h <- gsub("\"[^\"]*\"", "", header)
  n <- vapply(c(",", "\t", ";"), function(s) sum(strsplit(h, "")[[1]] == s), 0)
  if (max(n) == 0) "," else names(n)[which.max(n)]
}

# Tidy a table as read: no blank rows, no empty columns without a name, unique column names, and numbers typed with
# thousands separators ("3,285.7") or, in semicolon files, decimal commas ("5,2") read as numbers. Row names keep the
# row numbers of the table before blank rows were dropped, so that messages can name the row.
pb_tidy_table <- function(d, decimal_comma = FALSE, above = 0L) {
  n <- trimws(names(d)); n[is.na(n)] <- ""
  empty <- vapply(d, function(v) all(is.na(v)), NA, USE.NAMES = FALSE)
  keep <- !(empty & !nzchar(n))
  d <- d[keep]; n <- n[keep]
  n[!nzchar(n)] <- paste("Column", which(keep)[!nzchar(n)])
  names(d) <- make.unique(n, sep = "_")
  rownames(d) <- seq_len(nrow(d)) + above
  if (ncol(d)) d <- d[rowSums(!is.na(d)) > 0, , drop = FALSE]
  for (j in seq_along(d)) if (is.character(d[[j]])) {
    v <- trimws(d[[j]]); ok <- !is.na(v)
    hit <- ok & grepl(if (decimal_comma) "^-?[0-9]+,[0-9]+$" else "^-?[0-9]{1,3}(,[0-9]{3})+([.][0-9]+)?$", v)
    if (any(hit)) v[hit] <- if (decimal_comma) sub(",", ".", v[hit], fixed = TRUE) else gsub(",", "", v[hit], fixed = TRUE)
    if (any(ok) && mean(!is.na(pb_num(v[ok]))) > 0.8) d[[j]] <- pb_as_typed(v)
  }
  d
}

# A column of numbers as numbers, but only when every cell reads the same afterwards. Otherwise it stays text, because it
# may hold genotype codes: 001 would become 1, 1E2 would become 100, and 1.1 and 1.10 would become one genotype. The
# analyses read the numbers of a trait from text as well (pb_num).
pb_as_typed <- function(v) {
  x <- utils::type.convert(v, as.is = TRUE, na.strings = character())
  ok <- !is.na(v)
  if (is.numeric(x) && all(!is.na(x[ok])) && all(as.character(x[ok]) == v[ok])) x else v
}

# Descriptive statistics of a trait, as PBTools DescriptiveStatistics() with the statistics its analysis dialogs ask
# for (number of non-missing observations, mean, standard deviation). By environment when `env` is given (PBTools:
# single environment); over all rows otherwise (PBTools: one-stage on the plot data, two-stage on the stage-1 means).
pb_descriptive <- function(data, traits, env = NULL) {
  env <- pb_null_if_empty(env)
  pb_check_cols(data, traits, env)
  data <- as.data.frame(data)
  grp <- if (is.null(env)) factor(rep("all", nrow(data))) else pb_factor(data[[env]])
  out <- lapply(traits, function(tr) {
    s <- lapply(split(pb_num(data[[tr]]), grp), function(y) {
      y <- y[!is.na(y)]
      c(length(y), if (length(y)) mean(y) else NA_real_, if (length(y) > 1) stats::sd(y) else NA_real_)
    })
    s <- do.call(rbind, s)
    data.frame(Trait = tr, Environment = levels(grp), `N non-missing` = as.integer(s[, 1]), Mean = s[, 2], SD = s[, 3],
               row.names = NULL, check.names = FALSE)
  })
  out <- pb_bind(out)
  if (is.null(env)) out$Environment <- NULL
  out
}

pb_check_cols <- function(data, ...) {
  cols <- unlist(list(...)); cols <- cols[!is.na(cols) & nzchar(cols)]
  miss <- setdiff(cols, names(data))
  if (length(miss)) stop("Column not found in the data: ", paste(miss, collapse = ", "), call. = FALSE)
  if (anyDuplicated(cols)) stop("The same column was chosen for two different roles.", call. = FALSE)
  invisible(TRUE)
}

# factors with trimmed labels, as PBTools does (trimStrings + factor)
pb_factor <- function(x) factor(trimws(as.character(x)))

# Random design terms of a single-environment model, exactly as in PBTools ssa.test (design structure only;
# the genotype term is added by the caller). `longer_row` is used by the latinized row-column design.
pb_design_terms <- function(design, block, column = NULL, rep = NULL, longer_row = FALSE) {
  q <- function(x) paste0("`", x, "`")
  b <- q(block); k <- if (!is.null(column)) q(column); r <- if (!is.null(rep)) q(rep)
  switch(design,
    RCB = , AugRCB = c(sprintf("(1|%s)", b)),
    AugLS = c(sprintf("(1|%s)", b), sprintf("(1|%s)", k)),
    Alpha = c(sprintf("(1|%s/%s)", r, b)),
    RowCol = c(sprintf("(1|%s)", r), sprintf("(1|%s:%s)", r, b), sprintf("(1|%s:%s)", r, k)),
    LatinAlpha = c(sprintf("(1|%s)", r), sprintf("(1|%s)", b), sprintf("(1|%s:%s)", r, b)),
    LatinRowCol = if (longer_row) c(sprintf("(1|%s)", r), sprintf("(1|%s)", k), sprintf("(1|%s:%s)", r, k), sprintf("(1|%s)", b))
                  else c(sprintf("(1|%s)", r), sprintf("(1|%s)", b), sprintf("(1|%s:%s)", r, b), sprintf("(1|%s)", k)),
    stop("Unknown design: ", design, call. = FALSE))
}

# Variance components of an lme4 fit as a data frame (Group, Variance, SD)
pb_varcomp <- function(m) {
  v <- as.data.frame(lme4::VarCorr(m))
  design <- v$grp == "Residual" & seq_len(nrow(v)) < nrow(v)   # a column of the data called Residual; the error is the last row
  v$grp[design] <- "Residual (column)"
  data.frame(Group = gsub("`", "", v$grp), Variance = v$vcov, SD = v$sdcor, stringsAsFactors = FALSE)
}

# Likelihood ratio test of two nested lme4 fits. refit = FALSE compares the REML fits, as PBTools does for a random
# term; refit = TRUE refits with ML (fixed genotype term). P is the p-value to use; `P (chi-square)` is the one of
# anova() and PBTools, the same for a fixed term.
pb_lrt <- function(m_without, m_with, refit = FALSE, label = NULL) {
  a <- suppressMessages(stats::anova(m_without, m_with, refit = refit))
  data.frame(Test = label %||% NA_character_, Model = c("without", "with"), AIC = a$AIC, BIC = a$BIC, logLik = a$logLik,
             Chisq = c(NA, a$Chisq[2]), Df = c(NA, a$Df[2]), P = c(NA, if (refit) a$`Pr(>Chisq)`[2] else pb_boundary_p(a$Chisq[2], a$`Pr(>Chisq)`[2])),
             `P (chi-square)` = c(NA, a$`Pr(>Chisq)`[2]), check.names = FALSE, stringsAsFactors = FALSE)
}
# p-value of the test of one variance against 0. A variance cannot be negative, so the null value lies on the boundary
# and the statistic follows an equal mixture of 0 and chi-square with 1 df (Self & Liang 1987; Stram & Lee 1994): half
# the chi-square p-value, and 1 when the statistic is 0.
pb_boundary_p <- function(chisq, p) ifelse(chisq > 1e-8, p / 2, 1)

pb_fit <- function(formula, data, REML = TRUE, weights = NULL) {
  f <- stats::as.formula(formula)
  ctl <- lme4::lmerControl(check.conv.singular = "ignore")
  if (is.null(weights)) suppressMessages(lme4::lmer(f, data = data, REML = REML, control = ctl))
  else { data$.w <- weights; suppressMessages(lme4::lmer(f, data = data, REML = REML, weights = .w, control = ctl)) }
}

# BLUEs of a fixed factor with their SE (emmeans), and BLUPs (intercept + random effect, as PBTools reports them)
pb_blue <- function(m, term) {
  e <- as.data.frame(emmeans::emmeans(m, term, lmer.df = "asymptotic"))
  data.frame(Genotype = as.character(e[[term]]), Mean = e$emmean, SE = e$SE, stringsAsFactors = FALSE)
}
pb_blup <- function(m, term) {
  co <- stats::coef(m)[[term]]
  data.frame(Genotype = rownames(co), Mean = co[["(Intercept)"]], stringsAsFactors = FALSE)
}

pb_diag_frame <- function(m, trait, env = NA) {
  data.frame(Trait = trait, Environment = env, Fitted = as.numeric(stats::fitted(m)), Residual = as.numeric(stats::resid(m)), stringsAsFactors = FALSE)
}

# p-value of a 1-df chi-square, formatted
pb_fmt_p <- function(p) ifelse(is.na(p), "", ifelse(p < 0.0001, "<0.0001", formatC(p, format = "f", digits = 4)))
