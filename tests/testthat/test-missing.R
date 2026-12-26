rcb <- read.csv(file.path(repo_root, "reference/data/RCB_ME.csv"))
rcb$Block <- factor(rcb$Block)

test_that("no missing-value note when at least 80% of the rows have a value", {
  expect_length(pb_sea(rcb, "Yield", "Genotype", "RCB", "Block", env = "Env")$missing, 0)
  expect_length(pb_one_stage(rcb, "Yield", "Genotype", "Env", "RCB", "Block")$missing, 0)
})

test_that("more than 20% missing gives a note but the analysis still runs", {
  d <- rcb; e1 <- which(d$Env == levels(factor(d$Env))[1]); d$Yield[e1[1:round(0.3 * length(e1))]] <- NA
  s <- pb_sea(d, "Yield", "Genotype", "RCB", "Block", env = "Env")
  expect_length(s$missing, 1)
  expect_match(s$missing, levels(factor(d$Env))[1], fixed = TRUE)
  expect_equal(nrow(s$summary), nlevels(factor(d$Env)))
  expect_length(pb_sea_anova(d, "Yield", "Genotype", "Block", env = "Env")$missing, 1)
  s1 <- pb_stage1(d, "Yield", "Genotype", "RCB", "Block", env = "Env")
  expect_length(pb_two_stage(s1)$missing, 1)                 # carried over from stage 1
  expect_length(pb_one_stage(d, "Yield", "Genotype", "Env", "RCB", "Block")$missing, 0)   # 30% of one site < 20% overall

  d$Yield[seq(1, nrow(d), by = 4)] <- NA                     # about 27% overall
  expect_length(pb_one_stage(d, "Yield", "Genotype", "Env", "RCB", "Block")$missing, 1)
  m <- pb_combined_anova(d, "Yield", "Genotype", "Env", "Block")$missing   # a genotype has also lost a whole environment
  expect_length(m, 2); expect_match(m[1], "no values for", fixed = TRUE)
})

test_that("the missing-value note does not take the number of environments for an environment name", {
  s <- data.frame(Trait = "Y", `N read` = 10, `N used` = 5, Environments = 3, check.names = FALSE)
  expect_match(pb_missing_notes(s), "^Y: 5 of 10")
})
