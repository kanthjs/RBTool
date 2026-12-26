# Empty genotype x environment cells, traits missing in part of the data, and data without GxE variance
rice <- read.csv(file.path(repo_root, "prototype/app/examples/rcb_11sites.csv"))
maize <- read.csv(file.path(repo_root, "prototype/app/examples/maize_ge2.csv"))
hole <- rice[!(rice$Genotype == "GEN1" & rice$Env == "E1"), ]
no_gxe_data <- function() {
  d <- expand.grid(R = 1:3, G = paste0("G", 1:8), E = paste0("E", 1:5)); set.seed(3); g <- rnorm(8, 0, 4); set.seed(4)
  d$Y <- 50 + g[as.integer(d$G)] + rnorm(120, 0, 3); d$Z <- 10 + rnorm(8)[as.integer(d$G)] + rnorm(120); d
}

test_that("combined ANOVA, environments fixed, gives means and comparisons when a cell is empty", {
  expect_silent(x <- pb_combined_anova(hole, "Yield", "Genotype", "Env", "Block", env_random = FALSE))
  # the same means from the additive model, its covariance rescaled to the pooled error by hand
  d <- hole; for (v in c("Genotype", "Env", "Block")) d[[v]] <- pb_factor(d[[v]])
  add <- lm(Yield ~ Env + Env:Block + Genotype, d); full <- lm(Yield ~ Env + Env:Block + Genotype * Env, d)
  e <- as.data.frame(suppressMessages(emmeans::emmeans(add, "Genotype", vcov. = vcov(add) * (sigma(full) / sigma(add))^2)))
  expect_equal(x$geno$Mean, e$emmean, tolerance = 1e-8); expect_equal(x$geno$SE, e$SE, tolerance = 1e-8)
  expect_true(all(is.finite(unlist(x$info[c("Average SED", "LSD (5%)")]))))
  expect_equal(df.residual(x$models[[1]]), df.residual(full)); expect_equal(sum(resid(x$models[[1]])^2), sum(resid(full)^2))
  expect_match(x$missing[1], "no values for GEN1 in E1", fixed = TRUE)
  expect_silent(p <- pb_pairwise(x$models, "Genotype", "Tukey", all = TRUE))
  expect_equal(nrow(p$table), 105); expect_equal(nrow(p$letters), 15); expect_false(anyNA(p$table$Lower))
  expect_silent(pb_pairwise(x$models, "Genotype", "Dunnett", control = "GEN1"))
  # agricolae compares plain means: said when they differ from the adjusted ones
  expect_match(pb_classic_compare(x$models, "Genotype", "LSD")$warning, "GEN1", fixed = TRUE)
})

test_that("complete data keep the full model and get no note or warning", {
  for (rnd in c(TRUE, FALSE)) {
    x <- pb_combined_anova(rice, "Yield", "Genotype", "Env", "Block", env_random = rnd)
    expect_length(x$missing, 0); expect_length(pb_classic_compare(x$models, "Genotype", "DMRT")$warning, 0)
    expect_equal(x$geno$Mean, unname(c(tapply(rice$Yield, pb_factor(rice$Genotype), mean))), tolerance = 1e-8)
  }
})

test_that("a mean that cannot be estimated stops the comparison with a plain message", {
  m <- lm(Yield ~ Env * Genotype, transform(hole, Env = factor(Env), Genotype = factor(Genotype)))
  expect_error(pb_pairwise(list(Yield = m), "Genotype", "Tukey"), "GEN1 cannot be estimated", fixed = TRUE)
})

test_that("no GxE variance: WAASB is 0 for all, without ranks or stability scores", {
  w <- pb_waasb(no_gxe_data(), "Y", "G", "E", "R")
  expect_true(w$no_gxe); expect_true(all(w$table$WAASB == 0)); expect_true(all(is.na(w$table$`Rank: WAASB`)))
  expect_false(pb_waasb(rice, "Yield", "Genotype", "Env", "Block")$no_gxe)
  m <- pb_multi_trait(no_gxe_data(), c("Y", "Z"), "G", "E", "R"); expect_setequal(m$no_gxe, c("Y", "Z"))
  # metan uses the 0-100 score of the mean for such traits
  expect_equal(unname(m$model$T1$model$WAASBY[1:8]), w$table$`Mean (0-100)`, tolerance = 1e-8)
})

test_that("multi-trait selection says what it leaves out for all traits", {
  tr <- c("KW", "ED", "PH"); f <- function(d) pb_multi_trait(d, tr, "GEN", "ENV", "REP", lower = "PH")
  expect_length(f(maize)$missing, 0); expect_length(f(maize)$no_gxe, 0)
  d <- maize; d$PH[d$ENV == "A1"] <- NA
  expect_equal(f(d)$missing, "Environment A1 is left out for all traits, because PH has no values there.")
  d$ED[which(d$ENV == "A2")[1]] <- NA; expect_match(f(d)$missing[2], "^1 of 117 plots miss a value")
  d <- maize; d$ED[d$GEN == "H1"] <- NA; expect_match(f(d)$missing, "Genotype H1 is left out for all traits, because ED", fixed = TRUE)
})
