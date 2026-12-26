# p-values of the likelihood ratio tests of variances, on the boundary of the parameter space
rice <- read.csv(file.path(repo_root, "prototype/app/examples/rcb_11sites.csv"))

test_that("the p-value of a variance is half the chi-square p-value, and 1 for a statistic of 0", {
  l <- pb_sea(rice, "Yield", "Genotype", "RCB", "Block", env = "Env", random = TRUE)
  x <- l$lrt[!is.na(l$lrt$Chisq), ]; k <- x$Chisq > 1e-8
  expect_equal(x$`P (chi-square)`[k], pchisq(x$Chisq[k], 1, lower.tail = FALSE)); expect_equal(x$P[k], x$`P (chi-square)`[k] / 2)
  expect_equal(l$summary$`LRT p-value`, x$P)
  expect_equal(pb_boundary_p(c(0, -1e-13, 2.705543), c(1, 1, 0.1)), c(1, 1, 0.05))
  w <- pb_waasb(rice, "Yield", "Genotype", "Env", "Block")$lrt; expect_equal(w$P[2:3], w$`Pr(>Chisq)`[2:3] / 2)
})

test_that("a fixed genotype term keeps the chi-square p-value; the random terms do not", {
  x <- pb_one_stage(rice, "Yield", "Genotype", "Env", "RCB", "Block")$lrt; x <- x[!is.na(x$Chisq), ]
  expect_equal(x$P[1], x$`P (chi-square)`[1]); expect_equal(x$P[-1], x$`P (chi-square)`[-1] / 2)
})
