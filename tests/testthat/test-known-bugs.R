# Correct behaviour for bugs that are known and NOT fixed yet (checked on 771d5f3), so these tests fail when they run.
# They are skipped unless RBTOOL_KNOWN_BUGS=1. When a bug is fixed, move its test to the matching file and drop the
# known_bug() line.
known_bug <- function(what) skip_if_not(identical(Sys.getenv("RBTOOL_KNOWN_BUGS"), "1"), paste("known bug not fixed yet:", what))
rcb <- read.csv(file.path(repo_root, "prototype/app/examples/rcb_11sites.csv"))

test_that("one-stage heritability divides the error by the plots per genotype once", {
  known_bug("reps already counts all environments and is multiplied by n_env again (as PBTools)")
  o <- pb_one_stage(rcb, "Yield", "Genotype", "Env", "RCB", "Block", random = TRUE)
  v <- setNames(o$varcomp$Variance, o$varcomp$Group)
  h2 <- v["Genotype"] / (v["Genotype"] + v["Genotype:Env"] / 11 + v["Residual"] / 33)
  expect_equal(o$info$Heritability, unname(h2), tolerance = 1e-6)
})

test_that("the AMMI Total row counts the interaction once", {
  known_bug("metan adds the PC rows to GEN:ENV in the total")
  a <- pb_ammi(rcb, "Yield", "Genotype", "Env", "Block")$anova
  expect_equal(a$Df[a$Source == "Total"], nrow(rcb) - 1)
})

test_that("stability statistics run when fewer than two AMMI axes are significant", {
  known_bug("metan::ge_stats stops with \"'x' and 'w' must have the same length\"")
  set.seed(5)
  d <- expand.grid(R = 1:2, G = paste0("G", 1:5), E = paste0("E", 1:4))
  d$Y <- 50 + rnorm(40, 0, 3)
  expect_equal(nrow(pb_stability_stats(d, "Y", "G", "E", "R")$table), 5)
})

test_that("the missing-value note does not take the number of environments for an environment name", {
  known_bug("s$Environment partially matches the column Environments")
  s <- data.frame(Trait = "Y", `N read` = 10, `N used` = 5, Environments = 3, check.names = FALSE)
  expect_match(pb_missing_notes(s), "^Y: 5 of 10")
})
