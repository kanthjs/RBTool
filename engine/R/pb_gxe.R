# Genotype x environment and stability (PBTools: Analysis > GxE: stability models and multiplicative models).
# Computed with the metan package (Olivoto & Lucio 2020) on plot data with replicates; the PBTools form of Shukla's
# model is fitted with nlme for comparison.

pb_gxe_data <- function(data, trait, geno, env, rep) {
  pb_check_cols(data, trait, geno, env, rep)
  d <- data.frame(ENV = pb_factor(data[[env]]), GEN = pb_factor(data[[geno]]), REP = pb_factor(data[[rep]]), Y = pb_num(data[[trait]]))
  d <- droplevels(d[stats::complete.cases(d), ])   # an environment without values of the trait is left out
  if (!nrow(d)) stop(sprintf("Column %s has no numbers.", trait), call. = FALSE)
  if (nlevels(droplevels(d$ENV)) < 3) stop("GxE and stability analyses need at least three environments.", call. = FALSE)
  if (nlevels(droplevels(d$GEN)) < 3) stop("GxE and stability analyses need at least three genotypes.", call. = FALSE)
  gap <- which(table(d$GEN, d$ENV) == 0, arr.ind = TRUE)
  if (nrow(gap)) {
    nm <- paste(levels(d$GEN)[gap[, 1]], "in", levels(d$ENV)[gap[, 2]])
    stop("Every genotype must be tested in every environment (the data are not complete). Missing: ", paste(utils::head(nm, 5), collapse = ", "),
         if (length(nm) > 5) sprintf(" and %d more", length(nm) - 5), ". Leave out these genotypes or environments, or use the mixed model on the Multi-environment page.", call. = FALSE)
  }
  for (e in levels(droplevels(d$ENV))) pb_need_levels(d[d$ENV == e, ], "REP", e, labels = rep)
  droplevels(d)
}
pb_metan <- function(expr) suppressMessages(suppressWarnings(expr))

# Regression of each genotype on the environmental index (site mean minus grand mean), both with metan::ge_reg:
# Finlay-Wilkinson (1963): the slope b1 (the PBTools slope); Eberhart-Russell (1966): the slope b1 and the deviation
# from regression s2di, with the joint-regression ANOVA. A genotype is stable in the Eberhart-Russell sense when b1 does
# not differ from 1 and s2di does not differ from 0.
pb_reg_fit <- function(data, trait, geno, env, rep) {
  d <- pb_gxe_data(data, trait, geno, env, rep)
  r <- pb_metan(metan::ge_reg(d, ENV, GEN, REP, Y, verbose = FALSE))$Y
  cell <- stats::aggregate(Y ~ GEN + ENV, d, mean)
  idx <- stats::aggregate(Y ~ ENV, d, mean); idx$Index <- idx$Y - mean(d$Y)
  cell$Index <- idx$Index[match(cell$ENV, idx$ENV)]
  list(g = as.data.frame(r$regression), anova = as.data.frame(r$anova), cell = setNames(cell, c("Genotype", "Environment", "Mean", "Index")),
       env_index = data.frame(Environment = idx$ENV, Mean = idx$Y, Index = idx$Index))
}
pb_fw <- function(data, trait, geno, env, rep) {
  f <- pb_reg_fit(data, trait, geno, env, rep); g <- f$g
  tab <- data.frame(Genotype = g$GEN, Mean = g$b0, Slope = g$b1, `t (b1 = 1)` = as.numeric(g[["t(b1=1)"]]), `p (b1 = 1)` = as.numeric(g$pval_t),
                    R2 = g$R2, check.names = FALSE)
  list(table = tab, cell = f$cell, env_index = f$env_index, trait = trait)
}
pb_er <- function(data, trait, geno, env, rep, alpha = 0.05) {
  f <- pb_reg_fit(data, trait, geno, env, rep); g <- f$g
  pt <- as.numeric(g$pval_t); pf <- as.numeric(g$pval_f)
  resp <- ifelse(pt >= alpha, "average (b1 = 1)", ifelse(g$b1 > 1, "above average (b1 > 1)", "below average (b1 < 1)"))
  tab <- data.frame(Genotype = g$GEN, Mean = g$b0, Slope = g$b1, `t (b1 = 1)` = as.numeric(g[["t(b1=1)"]]), `p (b1 = 1)` = pt,
                    `Deviation variance (s2di)` = g$s2di, `F (s2di = 0)` = g[["F(s2di=0)"]], `p (s2di = 0)` = pf, R2 = g$R2, RMSE = g$RMSE,
                    Response = resp, Predictable = ifelse(pf >= alpha, "yes (s2di = 0)", "no (s2di > 0)"),
                    `Stable (Eberhart-Russell)` = ifelse(pt >= alpha & pf >= alpha, "yes", "no"), check.names = FALSE)
  list(table = tab, anova = f$anova, cell = f$cell, env_index = f$env_index, alpha = alpha, trait = trait)
}

# Shukla's stability variance (Shukla 1972) with metan; and the model PBTools uses: residual variance per genotype of the
# additive model fitted to the genotype x environment means (nlme::gls with varIdent), with the 95% confidence interval of each SD.
pb_shukla <- function(data, trait, geno, env, rep) {
  d <- pb_gxe_data(data, trait, geno, env, rep)
  s <- as.data.frame(pb_metan(metan::Shukla(d, ENV, GEN, REP, Y, verbose = FALSE))$Y)
  tab <- data.frame(Genotype = as.character(s$GEN), Mean = s$Y, `Shukla variance` = s$ShuklaVar, `Rank of mean` = s$rMean,
                    `Rank of Shukla variance` = s$rShukaVar, `Sum of ranks (Kang)` = s$ssiShukaVar, check.names = FALSE)
  cell <- stats::aggregate(Y ~ GEN + ENV, d, mean)
  pb <- tryCatch(pb_shukla_gls(cell), error = function(e) conditionMessage(e))
  list(table = tab, pbtools = pb, trait = trait)
}
pb_shukla_gls <- function(cell) {
  m <- nlme::gls(Y ~ GEN + ENV, data = cell, weights = nlme::varIdent(form = ~ 1 | GEN))
  lv <- levels(cell$GEN)
  ratio <- stats::coef(m$modelStruct$varStruct, unconstrained = FALSE, allCoef = TRUE)   # SD relative to the first genotype
  s <- unname(m$sigma * ratio[lv])
  se <- pb_log_sd_se(m, cell, s); z <- stats::qnorm(0.975)
  data.frame(Genotype = lv, Lower = s * exp(-z * se), Estimate = s, Upper = s * exp(z * se))
}
# Standard errors of the logs of the residual SDs `s` (one per genotype) at the REML estimates of the model `m`, from
# the observed information in closed form: with P = V^-1 - V^-1 X (X'V^-1 X)^-1 X'V^-1 and D_i = dV / d log(s_i),
#   I_ij = y'P D_i P D_j P y - tr(P D_i P D_j) / 2 + (i = j) (tr(P D_ii) - y'P D_ii P y) / 2,   D_ii = 2 D_i.
# nlme::intervals() takes these derivatives by finite differences, and its bounds changed by up to 35% between computers;
# PBTools also multiplies the bounds of s_1 with those of s_i / s_1, which is much too wide for every genotype but the first.
pb_log_sd_se <- function(m, cell, s) {
  g <- as.integer(cell$GEN); v <- s[g]^2
  X <- stats::model.matrix(~ GEN + ENV, cell); W <- X / v
  P <- diag(1 / v) - W %*% solve(crossprod(X, W), t(W))
  r <- drop(P %*% cell$Y); Z <- outer(g, seq_along(s), "==") * 1
  A <- Z * v; B <- Z * (r * v)
  info <- 4 * crossprod(B, P %*% B) - 2 * crossprod(A, P^2 %*% A) + 2 * diag(colSums(Z * (v * diag(P) - v * r^2)))
  V <- tryCatch(solve(info), error = function(e) NULL)
  if (is.null(V) || any(!is.finite(diag(V)) | diag(V) <= 0)) return(rep(NA_real_, length(s)))   # an SD near 0 has no interval
  sqrt(diag(V))
}

# Several stability statistics in one table, with ranks: the statistics of metan::ge_stats, each from its own metan
# function. ge_stats itself stops when fewer than two AMMI terms are significant (in metan::ammi_indexes), and it joins
# tables sorted in different orders without matching the names; here every value is matched by genotype. The genotypes
# are coded G0001, G0002, ... while metan runs, so that no name can be changed or sorted differently.
# prob = 0.25 (z = 0.674) for the Annicchiarico index, the default of metan::Annicchiarico; ge_stats has 0.05 (1.645).
pb_stability_stats <- function(data, trait, geno, env, rep) {
  d <- pb_gxe_data(data, trait, geno, env, rep)
  lv <- levels(d$GEN); code <- sprintf("G%04d", seq_along(lv)); levels(d$GEN) <- code
  at <- function(t, col, by = "GEN") t[[col]][match(code, as.character(t[[by]]))]
  eco <- pb_metan(metan::ecovalence(d, ENV, GEN, REP, Y, verbose = FALSE))$Y
  shu <- pb_metan(metan::Shukla(d, ENV, GEN, REP, Y, verbose = FALSE))$Y
  reg <- pb_metan(metan::ge_reg(d, ENV, GEN, REP, Y, verbose = FALSE))$Y$regression
  ann <- pb_metan(metan::Annicchiarico(d, ENV, GEN, REP, Y, prob = 0.25, verbose = FALSE))$Y$general
  sup <- pb_metan(metan::superiority(d, ENV, GEN, Y, verbose = FALSE))$Y$index
  asv <- pb_asv(pb_metan(metan::performs_ammi(d, ENV, GEN, REP, Y, verbose = FALSE))$Y)
  wsb <- pb_metan(metan::waasb(d, ENV, GEN, REP, Y, verbose = FALSE))$Y$model; wsb <- wsb[wsb$type == "GEN", ]
  if (pb_no_gxe(as.data.frame(wsb))) wsb$WAASB <- 0          # no GxE variance: all interaction BLUPs are 0
  cell <- tapply(d$Y, list(d$GEN, d$ENV), mean); m <- unname(rowMeans(cell))
  tab <- data.frame(Genotype = lv, Mean = m, `CV (%)` = unname(100 * apply(cell, 1, stats::sd) / m), `Wricke ecovalence` = at(eco, "Ecoval"),
                    `Shukla variance` = at(shu, "ShuklaVar"), `Slope b1` = at(reg, "b1"), `Deviation s2di` = at(reg, "s2di"),
                    `R2 of regression` = at(reg, "R2"), `Annicchiarico Wi (%)` = at(ann, "Wi"), `Lin & Binns superiority Pi` = at(sup, "Pi_a"),
                    `AMMI stability value (ASV)` = at(asv, "ASV", "Genotype"), WAASB = at(wsb, "WAASB", "Code"), check.names = FALSE)
  ranks <- data.frame(Genotype = lv, `Rank: mean` = rank(-tab$Mean), `Rank: ecovalence` = rank(tab$`Wricke ecovalence`), `Rank: Shukla` = rank(tab$`Shukla variance`),
                      `Rank: Annicchiarico` = rank(-tab$`Annicchiarico Wi (%)`), `Rank: superiority` = rank(tab$`Lin & Binns superiority Pi`),
                      `Rank: ASV` = rank(tab$`AMMI stability value (ASV)`), check.names = FALSE)
  list(table = tab, ranks = ranks, trait = trait)
}

# AMMI stability value (Purchase et al. 2000) and yield stability index of one trait of metan::performs_ammi, as
# metan::ammi_indexes, which stops when fewer than two terms are significant
pb_asv <- function(r) {
  g <- as.data.frame(r$model); g <- g[g$type == "GEN", ]; ss <- r$PCA$`Sum Sq`
  asv <- sqrt((ss[1] / ss[2] * g$PC1)^2 + g$PC2^2); ry <- rank(-g$Y); ra <- rank(asv)
  data.frame(Genotype = as.character(g$Code), Mean = g$Y, `Rank: mean` = ry, ASV = asv, `Rank: ASV` = ra, `Yield stability index (ssiASV)` = ra + ry, check.names = FALSE)
}

# AMMI (metan::performs_ammi): ANOVA with the PC terms, genotype and environment scores.
# Test of the terms: F_R (Cornelius 1993; Piepho 1995), not the F of metan with Gollob's degrees of freedom, which finds
# a significant PC1 in 19-66% of the data sets without any GxE. F_R of PC k tests the interaction left after the first
# k - 1 terms: F = (sum of squares of PC k, k + 1, ...) / ((g - k)(e - k)) / error mean square; for PC1 it is the
# F test of the whole interaction. n_sig counts the terms up to the first one with p >= 0.05.
# Total: metan adds the PC rows to GEN:ENV, of which they are parts.
pb_ammi <- function(data, trait, geno, env, rep) {
  d <- pb_gxe_data(data, trait, geno, env, rep)
  a <- pb_metan(metan::performs_ammi(d, ENV, GEN, REP, Y, verbose = FALSE))
  r <- a$Y
  an <- as.data.frame(r$ANOVA); names(an)[names(an) == "Proportion"] <- "% of GxE"; names(an)[names(an) == "Accumulated"] <- "Cumulative %"
  pc <- grepl("^PC", an$Source); k <- seq_len(sum(pc)); er <- an[an$Source == "Residuals", ]
  df_r <- (nlevels(d$GEN) - k) * (nlevels(d$ENV) - k)
  an$`Df of F_R` <- NA_real_; an$`Df of F_R`[pc] <- df_r
  an$`F value`[pc] <- rev(cumsum(rev(an$`Sum Sq`[pc]))) / df_r / er$`Mean Sq`
  an$`Pr(>F)`[pc] <- stats::pf(an$`F value`[pc], df_r, er$Df, lower.tail = FALSE)
  tot <- an$Source == "Total"; part <- !tot & !pc
  an$Df[tot] <- sum(an$Df[part]); an$`Sum Sq`[tot] <- sum(an$`Sum Sq`[part]); an$`Mean Sq`[tot] <- an$`Sum Sq`[tot] / an$Df[tot]
  an <- an[c("Source", "Df", "Sum Sq", "Mean Sq", "Df of F_R", "F value", "Pr(>F)", "% of GxE", "Cumulative %")]
  sc <- as.data.frame(r$model); names(sc)[names(sc) == "Code"] <- "Name"; names(sc)[names(sc) == "Y"] <- "Mean"
  list(anova = an, n_sig = sum(cumprod(an$`Pr(>F)`[pc] < 0.05)), scores = sc, asv = pb_asv(r), model = a, trait = trait)
}

# F test of the genotype x environment interaction: additive model (blocks within environments, genotypes) against the
# model with every genotype x environment mean, fitted as one additive model per environment
pb_gxe_test <- function(d) {
  rss <- function(m) c(sum(stats::resid(m)^2), stats::df.residual(m))
  full <- Reduce(`+`, lapply(split(d, d$ENV), function(x) rss(stats::lm(Y ~ GEN + REP, droplevels(x)))))
  d$BLK <- interaction(d$ENV, d$REP, drop = TRUE); add <- rss(stats::lm(Y ~ BLK + GEN, d))
  df <- add[2] - full[2]; f <- (add[1] - full[1]) / df / (full[1] / full[2])
  list(F = f, df = c(df, full[2]), p = stats::pf(f, df, full[2], lower.tail = FALSE))
}

# GGE biplot (metan::gge). centering "environment" = GGE; scaling "none" or "sd"; svp: singular value partitioning.
# gxe_test and cell (genotype x environment means) are for the reading of the biplot: whether there is an interaction at
# all, and the real correlations between environments.
pb_gge <- function(data, trait, geno, env, rep, scaling = "none", svp = "symmetrical") {   # PBTools default f = 0.5
  d <- pb_gxe_data(data, trait, geno, env, rep)
  g <- pb_metan(metan::gge(d, ENV, GEN, Y, centering = "environment", scaling = scaling, svp = svp))
  r <- g$Y
  sc <- rbind(data.frame(type = "GEN", Name = r$labelgen, PC1 = r$coordgen[, 1], PC2 = r$coordgen[, 2]),
              data.frame(type = "ENV", Name = r$labelenv, PC1 = r$coordenv[, 1], PC2 = r$coordenv[, 2]))
  list(explained = data.frame(PC = paste0("PC", seq_along(r$varexpl)), `% explained` = r$varexpl, check.names = FALSE),
       scores = sc, model = g, gxe_test = pb_gxe_test(d), cell = tapply(d$Y, list(d$GEN, d$ENV), mean), trait = trait)
}

# WAASB (Olivoto et al. 2019, metan::waasb): BLUP-based stability, the weighted average of the absolute scores of all
# the principal components of the BLUP matrix of the GxE effects (genotype and GxE random). WAASBY combines the mean
# and WAASB on 0-100 scales (metan's PctResp and PctWAASB); the app reweights them live with the same definition,
# WAASBY = (PctResp x wY + PctWAASB x (100 - wY)) / 100.
pb_waasb <- function(data, trait, geno, env, rep, higher = TRUE) {
  d <- pb_gxe_data(data, trait, geno, env, rep)
  w <- pb_metan(metan::waasb(d, ENV, GEN, REP, Y, mresp = if (higher) "h" else "l", wresp = 50, verbose = FALSE))
  r <- w$Y; m <- as.data.frame(r$model)
  g <- m[m$type == "GEN", ]; e <- m[m$type == "ENV", ]
  tab <- data.frame(Genotype = as.character(g$Code), Mean = g$Y, WAASB = g$WAASB, `Mean (0-100)` = round(g$PctResp, 10), `Stability (0-100)` = round(g$PctWAASB, 10),
                    `Rank: mean` = g$OrResp, `Rank: WAASB` = g$OrWAASB, check.names = FALSE)
  env_tab <- data.frame(Environment = as.character(e$Code), Mean = e$Y, WAASB = e$WAASB)
  # A GxE variance estimated as 0 makes every interaction BLUP 0: WAASB is 0 for all and no stability score exists.
  # metan gives NA and still numbers the genotypes 1, 2, 3, ... in `Rank: WAASB`.
  no_gxe <- pb_no_gxe(m)
  if (no_gxe) { tab$WAASB <- 0; tab$`Stability (0-100)` <- NA_real_; tab$`Rank: WAASB` <- NA_real_; env_tab$WAASB <- 0 }
  lrt <- as.data.frame(r$LRT); lrt$P <- pb_boundary_p(lrt$LRT, lrt$`Pr(>Chisq)`)
  list(table = tab, env = env_tab, no_gxe = no_gxe,
       lrt = lrt, estimates = as.data.frame(r$ESTIMATES), pca = as.data.frame(r$PCA),
       model = w, higher = higher, trait = trait)
}

# TRUE when metan::waasb found no GxE variance (`m`: the $model table of one trait)
pb_no_gxe <- function(m) { x <- m$WAASB[m$type == "GEN"]; anyNA(x) || max(x) <= 1e-8 * max(1, abs(m$Y)) }

# Multi-trait selection (Olivoto et al. 2019, 2021; metan): MTSI from the WAASBY of each trait (metan::mtsi), and MGIDI
# from the genotype BLUPs or means (metan::mgidi), both selecting SI percent of the genotypes nearest the ideotype.
# `lower`: traits for which lower values are better. Traits whose genotype BLUPs do not vary (no genetic variance) are
# left out of MGIDI on BLUPs, with a note.
pb_multi_trait <- function(data, traits, geno, env, rep, lower = character(), si = 15, wy = 50, mgidi_on = c("blup", "means")) {
  mgidi_on <- match.arg(mgidi_on)
  if (length(traits) < 2) stop("Choose at least two traits for multi-trait selection.", call. = FALSE)
  # metan gets the traits as T1, T2, ...; TT1, ... (and so on) when a genotype or environment has such a name
  used <- trimws(c(as.character(data[[geno]]), as.character(data[[env]]))); pre <- "T"
  while (any(paste0(pre, seq_along(traits)) %in% used)) pre <- paste0(pre, "T")
  safe <- paste0(pre, seq_along(traits)); lab <- stats::setNames(traits, safe)
  d0 <- pb_gxe_data(data, traits[1], geno, env, rep)        # checks the design on the first trait
  d <- data.frame(ENV = pb_factor(data[[env]]), GEN = pb_factor(data[[geno]]), REP = pb_factor(data[[rep]]))
  for (i in seq_along(traits)) d[[safe[i]]] <- pb_num(data[[traits[i]]])
  d_all <- d; d <- droplevels(d[stats::complete.cases(d), ])
  if (!nrow(d)) stop("No row has a value for every trait.", call. = FALSE)
  missing <- pb_dropped_notes(d_all, d, safe, lab)
  if (any(table(d$GEN, d$ENV) == 0)) stop("Every genotype must have all the traits in every environment (rows with a missing trait are left out).", call. = FALSE)
  ide <- ifelse(traits %in% lower, "l", "h")
  w <- pb_metan(metan::waasb(d, ENV, GEN, REP, dplyr::all_of(safe), mresp = ide, wresp = rep(wy, length(safe)), verbose = FALSE))
  no_gxe <- traits[vapply(safe, function(s) pb_no_gxe(as.data.frame(w[[s]]$model)), NA)]   # metan then uses the mean alone
  relabel <- function(x) { x <- as.data.frame(x); for (k in names(x)) if (is.character(x[[k]]) || is.factor(x[[k]])) { v <- as.character(x[[k]]); i <- v %in% safe; v[i] <- lab[v[i]]; x[[k]] <- v }
                           names(x) <- ifelse(names(x) %in% safe, lab[names(x)], names(x)); x }
  mt <- pb_metan(metan::mtsi(w, SI = si, verbose = FALSE))
  gm <- if (mgidi_on == "blup") as.data.frame(pb_metan(metan::gmd(w, "blupg", verbose = FALSE)))
        else { a <- stats::aggregate(d[safe], list(GEN = d$GEN), mean); a$GEN <- as.character(a$GEN); a }
  keep <- safe[vapply(safe, function(s) { x <- gm[[s]]; stats::sd(x) > 1e-8 * max(1, abs(mean(x))) }, NA)]
  dropped <- unname(lab[setdiff(safe, keep)])
  mg <- if (length(keep) >= 2) pb_metan(metan::mgidi(gm[c("GEN", keep)], SI = si, ideotype = ide[match(keep, safe)], verbose = FALSE))
  gmeans <- stats::aggregate(d[safe], list(Genotype = as.character(d$GEN)), mean); names(gmeans)[-1] <- traits
  list(mtsi = mt, mgidi = mg, model = w, traits = traits, gen_means = gmeans, lower = lower, si = si, wy = wy, mgidi_on = mgidi_on, dropped = dropped, no_gxe = no_gxe, missing = missing,
       mtsi_table = data.frame(Genotype = mt$MTSI$Genotype, MTSI = mt$MTSI$MTSI, Selected = ifelse(mt$MTSI$Genotype %in% mt$sel_gen, "yes", "")),
       mtsi_dif = relabel(mt$sel_dif_trait),
       mgidi_table = if (!is.null(mg)) data.frame(Genotype = mg$MGIDI$Genotype, MGIDI = mg$MGIDI$MGIDI, Selected = ifelse(mg$MGIDI$Genotype %in% mg$sel_gen, "yes", "")),
       mgidi_dif = if (!is.null(mg)) relabel(mg$sel_dif),
       mgidi_contri = if (!is.null(mg)) relabel(mg$contri_fac),
       relabel = relabel)
}

# What a multi-trait analysis leaves out for all traits because one trait is missing: environments, genotypes, plots.
pb_dropped_notes <- function(all, used, safe, lab) {
  out <- character()
  for (k in c("ENV", "GEN")) {
    what <- if (k == "ENV") "Environment" else "Genotype"
    for (g in setdiff(levels(all[[k]]), levels(used[[k]]))) {
      x <- all[which(all[[k]] == g), safe, drop = FALSE]; none <- safe[vapply(x, function(v) all(is.na(v)), NA)]
      out <- c(out, sprintf("%s %s is left out for all traits, because %s.", what, g,
                            if (length(none)) paste(paste(lab[none], collapse = ", "), "has no values there") else "no plot has a value for every trait"))
    }
  }
  rest <- all$ENV %in% levels(used$ENV) & all$GEN %in% levels(used$GEN)
  n <- sum(rest) - nrow(used)
  if (n > 0) out <- c(out, sprintf("%d of %d plots miss a value for at least one trait and are left out for all traits.", n, sum(rest)))
  out
}

# WAASBY over weighting scenarios (metan::wsmp): the ranks of the genotypes when the weight of the mean goes from 0 to
# 100 percent in steps of 5 (Olivoto et al. 2019, Fig. of the WAASY scenarios). higher: larger trait values are better.
pb_wsmp <- function(model, higher = TRUE) pb_metan(metan::wsmp(model, mresp = if (higher) 100 else 0, progbar = FALSE))
