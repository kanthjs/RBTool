# Small-sample inference of the mixed models: degrees of freedom, F test, Tukey intervals and the Cullis heritability,
# against the analysis of variance (balanced data) and direct matrix calculations (missing plots)
trial <- function(g = 6, r = 3, e = 1, drop = NULL, seed = 1) {
  set.seed(seed); d <- expand.grid(Genotype = sprintf("G%02d", seq_len(g)), Block = seq_len(r), Env = paste0("E", seq_len(e)))
  d$Yield <- 100 + rnorm(e, 0, 12)[as.integer(factor(d$Env))] + rnorm(g, 0, 8)[as.integer(d$Genotype)] + rnorm(r * e, 0, 9)[as.integer(interaction(d$Block, d$Env))] +
    rnorm(g * e, 0, 9)[as.integer(interaction(d$Genotype, d$Env))] + rnorm(nrow(d), 0, 6)
  if (length(drop)) d[-drop, ] else d
}

test_that("balanced RCBD: the F test, df and Tukey intervals of the mixed model are those of the ANOVA", {
  d <- trial(); m <- pb_sea(d, "Yield", "Genotype", "RCB", "Block"); a <- pb_sea_anova(d, "Yield", "Genotype", "Block")
  skip_if(min(m$varcomp$Variance) < 1e-6)
  expect_equal(m$ftest$`Df (denominator)`, 10, tolerance = 1e-5)
  expect_equal(m$ftest$`F value`, a$summary$`F (genotype)`, tolerance = 1e-4); expect_equal(m$ftest$`Pr(>F)`, a$summary$`P (genotype)`, tolerance = 1e-3)
  p <- pb_pairwise(m$models, "Genotype", "Tukey", all = TRUE)$table; q <- pb_pairwise(a$models, "Genotype", "Tukey", all = TRUE)$table
  expect_equal(p[c("Genotype i", "Genotype j")], q[c("Genotype i", "Genotype j")])
  expect_equal(p$Lower, q$Lower, tolerance = 1e-4); expect_equal(p$Upper, q$Upper, tolerance = 1e-4)
  p <- pb_pairwise(m$models, "Genotype", "Dunnett", control = "G02", all = TRUE)$table; q <- pb_pairwise(a$models, "Genotype", "Dunnett", control = "G02", all = TRUE)$table
  expect_equal(p$Lower, q$Lower, tolerance = 1e-4)
})

test_that("one-stage and two-stage, balanced: the genotypes are tested as against GxE in the combined ANOVA", {
  d <- trial(5, 3, 4); a <- pb_combined_anova(d, "Yield", "Genotype", "Env", "Block")$anova; a <- a[a$Source == "Genotype", ]
  o <- pb_one_stage(d, "Yield", "Genotype", "Env", block = "Block"); w <- pb_two_stage(pb_stage1(d, "Yield", "Genotype", block = "Block", env = "Env"))
  skip_if(min(o$varcomp$Variance) < 1e-6)
  for (x in list(o, w)) {
    expect_equal(x$ftest$`Df (denominator)`, 12, tolerance = 1e-4)
    expect_equal(x$ftest$`F value`, a$`F value`, tolerance = 1e-3); expect_equal(x$ftest$`Pr(>F)`, a$`Pr(>F)`, tolerance = 1e-2)
  }
})

test_that("missing plots: df from numerical derivatives and the information matrix", {
  d <- trial(5, 4, drop = c(2, 9, 17)); m <- pb_sea(d, "Yield", "Genotype", "RCB", "Block")$models[[1]]
  d$Genotype <- factor(d$Genotype); X <- model.matrix(~ Genotype, d); Z <- model.matrix(~ 0 + factor(Block), d); v <- pb_varcomp(m)$Variance
  G <- list(tcrossprod(Z), diag(nrow(d))); V <- function(v) v[1] * G[[1]] + v[2] * G[[2]]; Phi <- function(v) solve(t(X) %*% solve(V(v), X))
  Vi <- solve(V(v)); P <- Vi - Vi %*% X %*% Phi(v) %*% t(X) %*% Vi
  A <- 2 * solve(outer(1:2, 1:2, Vectorize(function(i, j) sum(diag(P %*% G[[i]] %*% P %*% G[[j]])))))
  k <- c(0, 1, -1, 0, 0); f <- function(v) drop(t(k) %*% Phi(v) %*% k)
  g <- vapply(1:2, function(i) { h <- 1e-4 * v[2] * (1:2 == i); (f(v + h) - f(v - h)) / (2e-4 * v[2]) }, 0)
  expect_equal(pb_contrast_df(k, pb_satterthwaite(m)), 2 * f(v)^2 / drop(g %*% A %*% g), tolerance = 1e-4)
  # all pairs at once give what emmeans gives pair by pair
  e <- as.data.frame(confint(emmeans::contrast(pb_emm(m, "Genotype"), "revpairwise", adjust = "tukey"))); p <- pb_pairwise(list(y = m), "Genotype", "Tukey", all = TRUE)$table
  expect_equal(p$Lower, e[[5]], tolerance = 1e-4); expect_equal(p$Difference, e$estimate)
})

test_that("Cullis heritability: the usual one when balanced, the matrix formula with missing plots", {
  s <- pb_sea(trial(10, 3), "Yield", "Genotype", "RCB", "Block", random = TRUE)$summary
  expect_gt(s$Heritability, 0.05); expect_equal(s$`Heritability (Cullis)`, s$Heritability, tolerance = 1e-6)
  o <- pb_one_stage(trial(10, 3, 4, seed = 3), "Yield", "Genotype", "Env", block = "Block", random = TRUE)$info
  expect_gt(o$Heritability, 0.05); expect_equal(o$`Heritability (Cullis)`, o$Heritability, tolerance = 1e-6)
  d <- trial(10, 3, drop = c(1, 11, 5, 22, 28)); d$Genotype <- factor(d$Genotype)
  r <- pb_sea(d, "Yield", "Genotype", "RCB", "Block", random = TRUE); v <- setNames(r$varcomp$Variance, r$varcomp$Group)
  Z <- model.matrix(~ 0 + Genotype, d); V <- v["Genotype"] * tcrossprod(Z) + v["Block"] * tcrossprod(model.matrix(~ 0 + factor(Block), d)) + v["Residual"] * diag(nrow(d))
  Vi <- solve(V); P <- Vi - tcrossprod(rowSums(Vi)) / sum(Vi); C <- v["Genotype"] * diag(10) - v["Genotype"]^2 * t(Z) %*% P %*% Z
  D <- outer(diag(C), diag(C), "+") - 2 * C
  expect_equal(r$summary$`Heritability (Cullis)`, unname(1 - mean(D[upper.tri(D)]) / (2 * v["Genotype"])), tolerance = 1e-6)
  dc <- load_design_cases()
  x <- pb_sea(dc$aug, "Y", "Entry", "AugRCB", "Block", random = TRUE, exclude_check = TRUE)$summary$`Heritability (Cullis)`
  expect_true(x >= 0 && x <= 1)
})

test_that("a block variance of 0 and two genotypes give finite tests", {
  d <- trial(4, 3); d$Yield <- c(10, 12, 15, 11, 12, 10, 14, 13, 11, 13, 16, 9)
  s <- pb_sea(d, "Yield", "Genotype", "RCB", "Block"); expect_equal(s$ftest$`Df (denominator)`, 6, tolerance = 1e-4)
  d <- d[d$Genotype %in% c("G01", "G02"), ]; s <- pb_sea(d, "Yield", "Genotype", "RCB", "Block")
  expect_true(is.finite(s$ftest$`Pr(>F)`)); expect_false(anyNA(pb_pairwise(s$models, "Genotype", "Tukey", all = TRUE)$table))
})

test_that("the PBTools intervals of a mixed model carry a warning, those of the ANOVA do not", {
  d <- trial(4, 3)
  expect_match(pb_pairwise(pb_sea(d, "Yield", "Genotype", "RCB", "Block")$models, "Genotype", "Tukey", method = "multcomp")$warning, "too narrow")
  expect_length(pb_pairwise(pb_sea_anova(d, "Yield", "Genotype", "Block")$models, "Genotype", "Tukey", method = "multcomp")$warning, 0)
})

test_that("2 genotypes x 2 blocks (1 error df): Tukey is the t test, in the mixed model and the ANOVA", {
  d <- trial(2, 2); d$Yield <- c(50, 60, 57, 64)
  a <- pb_pairwise(pb_sea_anova(d, "Yield", "Genotype", "Block")$models, "Genotype", "Tukey", all = TRUE)$table
  m <- pb_pairwise(pb_sea(d, "Yield", "Genotype", "RCB", "Block")$models, "Genotype", "Tukey", all = TRUE)$table
  expect_equal(a$Upper, 8.5 + qt(0.975, 1) * 1.5, tolerance = 1e-6); expect_equal(m$Upper, a$Upper, tolerance = 1e-4)
  expect_equal(pb_tukey_crit(0.05, 5, 12), qtukey(0.95, 5, 12) / sqrt(2)); expect_true(is.finite(pb_tukey_crit(0.05, 5, 1.5)))
})

test_that("a site where every plot has the same value is left out with a note, and the others are analysed", {
  d <- trial(5, 3, 3); d$Yield[d$Env == "E2"] <- 0; rest <- d[d$Env != "E2", ]
  for (rn in c(FALSE, TRUE)) {
    x <- pb_sea(d, "Yield", "Genotype", "RCB", "Block", env = "Env", random = rn)
    expect_match(x$missing, "same value in every plot of E2", all = FALSE); expect_equal(x$summary, pb_sea(rest, "Yield", "Genotype", "RCB", "Block", env = "Env", random = rn)$summary)
  }
  a <- pb_sea_anova(d, "Yield", "Genotype", "Block", env = "Env"); expect_equal(a$summary$Environment, c("E1", "E3")); expect_silent(pb_classic_compare(a$models, "Genotype"))
  w <- pb_two_stage(pb_stage1(d, "Yield", "Genotype", block = "Block", env = "Env"), weight = "gxe"); expect_equal(w$info$Environments, 2); expect_match(w$missing, "E2", all = FALSE)
  d$Yield <- 0; expect_error(pb_sea(d, "Yield", "Genotype", "RCB", "Block", env = "Env"), "All values of Yield are the same")
})

test_that("a trait without any error gives a heritability of 1", {
  d <- trial(6, 3); d$Yield <- 2 * as.integer(d$Genotype) + d$Block
  h <- suppressWarnings(pb_sea(d, "Yield", "Genotype", "RCB", "Block", random = TRUE))$summary; expect_equal(h$`Heritability (Cullis)`, 1, tolerance = 1e-6)
})
