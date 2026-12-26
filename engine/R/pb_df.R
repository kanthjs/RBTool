# Small-sample quantities of the mixed models, computed in closed form from the lme4 fit (random intercepts only, which
# is all the engine uses). With V = sum(theta_k Zk Zk') + s2 W^-1, P the REML projection and Phi = (X'V^-1 X)^-1:
#   degrees of freedom of a contrast c: 2 (c'Phi c)^2 / (g'A g) (Satterthwaite 1946; Giesbrecht & Burns 1985; Fai &
#     Cornelius 1996), g the derivatives of c'Phi c and A the inverse of the expected REML information of the variances.
#     In a balanced trial this is the error df of the analysis of variance. lmerTest does the same with numerical
#     derivatives, which took 25 s for 15 genotypes.
#   F test of the genotypes, with the denominator df of Fai & Cornelius (1996), as lmerTest::anova
#   heritability of Cullis, Smith & Coombes (2006): 1 - (mean variance of a difference of two BLUPs) / (2 s2g)
# PBTools uses the normal distribution (infinite df): with 2 to 4 replicates Tukey's test then finds a difference between
# equal genotypes in 8 to 20% of the trials instead of 5%.

pb_reml_parts <- function(m, lv = NULL) {
  X <- lme4::getME(m, "X"); Zt <- lme4::getME(m, "Zt"); s2 <- stats::sigma(m)^2; w <- stats::weights(m) / s2
  th <- lme4::getME(m, "theta")^2 * s2; part <- rep(seq_along(th), diff(lme4::getME(m, "Gp"))); d <- sqrt(th)[part]
  M <- Zt %*% Matrix::Diagonal(x = w)
  ZZ <- Matrix::tcrossprod(M, Zt); ZX <- as.matrix(M %*% X); XX <- crossprod(X, w * X)
  if (is.null(lv)) lv <- seq_along(d)   # the rows of Z'V^-1 Z to keep: all, or those of one term
  # V^-1 by the Woodbury identity, written so that a variance of 0 is no problem; the matrix to factor is sparse
  D <- Matrix::Diagonal(x = d); L <- Matrix::Cholesky(Matrix::forceSymmetric(Matrix::Diagonal(length(d)) + D %*% ZZ %*% D), LDL = FALSE)
  half <- function(B) as.matrix(Matrix::solve(L, Matrix::solve(L, D %*% B, system = "P"), system = "L"))
  hZ <- half(ZZ[, lv, drop = FALSE]); hX <- half(ZX)
  ZVX <- ZX[lv, , drop = FALSE] - crossprod(hZ, hX); Phi <- chol2inv(chol(XX - crossprod(hX)))
  ZPZ <- as.matrix(ZZ[lv, lv, drop = FALSE]) - crossprod(hZ) - ZVX %*% Phi %*% t(ZVX)
  list(Phi = Phi, ZVX = ZVX, ZPZ = ZPZ, theta = th, part = part, s2 = s2, nu = nrow(X) - ncol(X))
}

# Phi, the derivatives of Phi and the covariance of the estimated variances; the terms of the residual follow from PVP = P
pb_satterthwaite <- function(m) {
  r <- pb_reml_parts(m); K <- length(r$theta); k <- seq_len(K); at <- function(i) which(r$part == i)
  D <- lapply(k, function(i) crossprod(r$ZVX[at(i), , drop = FALSE] %*% r$Phi))
  D[[K + 1]] <- (r$Phi - Reduce(`+`, Map(`*`, D, r$theta))) / r$s2
  tr <- vapply(k, function(i) sum(diag(r$ZPZ)[at(i)]), 0); tr <- c(tr, (r$nu - sum(r$theta * tr)) / r$s2)
  I <- matrix(0, K + 1, K + 1)
  for (i in k) for (j in k) I[i, j] <- sum(r$ZPZ[at(i), at(j)]^2)
  I[K + 1, k] <- I[k, K + 1] <- (tr[k] - colSums(r$theta * I[k, k, drop = FALSE])) / r$s2
  I[K + 1, K + 1] <- (tr[K + 1] - sum(r$theta * I[k, K + 1])) / r$s2
  s <- 1 / sqrt(diag(I)); e <- eigen(I * outer(s, s), symmetric = TRUE); ok <- e$values > 1e-9   # terms that cannot be separated
  A <- 2 * outer(s, s) * (e$vectors[, ok, drop = FALSE] %*% (t(e$vectors[, ok, drop = FALSE]) / e$values[ok]))
  list(Phi = r$Phi, D = D, A = A)
}
# df of the contrast k of the fixed effects; in the form that emmeans calls (dffun, dfargs)
pb_contrast_df <- function(k, dfargs) {
  i <- which(k != 0); if (!length(i)) return(NA_real_)
  q <- function(S) sum(k[i] * (S[i, i, drop = FALSE] %*% k[i]))
  g <- vapply(dfargs$D, q, 0); 2 * q(dfargs$Phi)^2 / sum(g * (dfargs$A %*% g))
}

# Genotype means (emmeans) of a model with genotype fixed. Mixed models: SE from the model, as PBTools, with the df above
pb_emm <- function(m, geno) {
  e <- pb_quiet_df(suppressMessages(emmeans::emmeans(m, geno, lmer.df = "asymptotic")))
  if (inherits(m, "merMod")) { e@dffun <- pb_contrast_df; e@dfargs <- pb_satterthwaite(m) }
  e
}

# Tukey's critical value for |difference| / SED. qtukey() gives NaN below 2 df: two means need only t, and more of them
# get the Bonferroni value, which is a little larger
pb_tukey_crit <- function(alpha, n, df) vapply(df, function(v) if (n == 2) stats::qt(1 - alpha / 2, v) else
  if (v < 2) stats::qt(1 - alpha / (n * (n - 1)), v) else stats::qtukey(1 - alpha, n, v) / sqrt(2), 0)

# Tukey-Kramer intervals of all pairs of the means in `emm` (a mixed model), as emmeans::contrast(emm, "revpairwise") but
# computed for all pairs at once: emmeans takes 40 s for 150 genotypes, because it handles the df pair by pair
pb_tukey_mixed <- function(emm, lv, alpha) {
  L <- emm@linfct; b <- drop(L %*% emm@bhat); ij <- which(upper.tri(diag(length(lv))), arr.ind = TRUE); i <- ij[, 2]; j <- ij[, 1]   # the order of emmeans
  pair <- function(S) { S <- L %*% S %*% t(L); v <- diag(S); v[i] + v[j] - 2 * S[ij] }
  v <- pair(emm@V); g <- vapply(emm@dfargs$D, pair, v); g <- matrix(g, length(v))
  df <- signif(2 * v^2 / rowSums((g %*% emm@dfargs$A) * g), 6); u <- unique(df)
  h <- pb_tukey_crit(alpha, length(lv), u)[match(df, u)] * sqrt(v)
  data.frame(`Genotype i` = lv[i], `Genotype j` = lv[j], Difference = b[i] - b[j], Lower = b[i] - b[j] - h, Upper = b[i] - b[j] + h, check.names = FALSE)
}

# F test of the genotypes in a mixed model with genotype fixed
pb_geno_f <- function(m, geno) {
  s <- pb_satterthwaite(m); j <- which(attr(lme4::getME(m, "X"), "assign") == 1L); if (!length(j)) j <- seq_len(ncol(s$Phi))[-1]
  e <- eigen(s$Phi[j, j, drop = FALSE], symmetric = TRUE); q <- length(j); b <- lme4::fixef(m)[j]
  F <- sum(drop(crossprod(e$vectors, b))^2 / e$values) / q
  nu <- vapply(seq_len(q), function(i) { k <- numeric(ncol(s$Phi)); k[j] <- e$vectors[, i]; pb_contrast_df(k, s) }, 0)
  E <- sum((nu / (nu - 2))[nu > 2]); df2 <- if (q == 1) nu else if (E > q) 2 * E / (E - q) else 2
  data.frame(Source = "Genotype", `Df (numerator)` = q, `Df (denominator)` = df2, `F value` = F, `Pr(>F)` = stats::pf(F, q, df2, lower.tail = FALSE), check.names = FALSE)
}

# Heritability of Cullis for the random term `term`; `keep` picks the levels to compare (all when NULL)
pb_h2_cullis <- function(m, term, keep = NULL) {
  fl <- lme4::getME(m, "flist"); i <- match(term, gsub("`", "", names(fl))[attr(fl, "assign")]); Gp <- lme4::getME(m, "Gp")
  lv <- (Gp[i] + 1):Gp[i + 1]; if (!is.null(keep)) lv <- lv[keep(levels(fl[[attr(fl, "assign")[i]]]))]
  s2g <- unname(lme4::getME(m, "theta")[i])^2 * stats::sigma(m)^2; n <- length(lv)
  if (n < 2 || is.na(s2g)) return(NA_real_)
  if (s2g <= 0) return(0)
  if (stats::sigma(m)^2 < 1e-10 * s2g) return(1)   # no error: every BLUP is exact
  r <- pb_reml_parts(m, lv)
  # var(u - uhat) = s2g I - s2g^2 Z'PZ; the mean over the pairs of the variance of a difference is 2 (mean variance - mean covariance)
  C <- r$ZPZ; s2g * (mean(diag(C)) - (sum(C) - sum(diag(C))) / (n * (n - 1)))
}
