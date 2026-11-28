rcb <- read.csv(file.path(repo_root, "reference/data/RCB_ME.csv"))
one_rep <- rcb[rcb$Block == 1, ]

test_that("a single replicate stops with a plain message, not an lme4 / lm one", {
  rx <- "Column Block has only one level in environment E1, so there is no replication"
  expect_error(pb_sea(one_rep, "Yield", "Genotype", "RCB", "Block", env = "Env"), rx, fixed = TRUE)
  expect_error(pb_sea(one_rep, "Yield", "Genotype", "RCB", "Block", env = "Env", random = TRUE), rx, fixed = TRUE)
  expect_error(pb_sea_anova(one_rep, "Yield", "Genotype", "Block", env = "Env"), rx, fixed = TRUE)
  expect_error(pb_combined_anova(one_rep, "Yield", "Genotype", "Env", "Block"), rx, fixed = TRUE)
  expect_error(pb_one_stage(one_rep, "Yield", "Genotype", "Env", "RCB", "Block", random = TRUE), rx, fixed = TRUE)
  expect_error(pb_fw(one_rep, "Yield", "Genotype", "Env", "Block"), rx, fixed = TRUE)
  expect_error(pb_ammi(one_rep, "Yield", "Genotype", "Env", "Block"), rx, fixed = TRUE)
  e1 <- one_rep[one_rep$Env == "E1", ]
  expect_error(pb_sea(e1, "Yield", "Genotype", "RCB", "Block"), "Column Block has only one level, so", fixed = TRUE)
})

test_that("two-stage with one environment asks for two", {
  s1 <- pb_stage1(rcb[rcb$Env == "E1", ], "Yield", "Genotype", "RCB", "Block", env = "Env")
  expect_error(pb_two_stage(s1, random = TRUE), "needs at least two environments", fixed = TRUE)
})

test_that("combined ANOVA names the environment with too few observations", {
  d <- rcb; e2 <- which(d$Env == "E2"); d$Yield[e2[-(1:2)]] <- NA
  expect_error(pb_combined_anova(d, "Yield", "Genotype", "Env", "Block"), "Too few observations of Yield in environment E2.", fixed = TRUE)
})

test_that("DMRT with unequal replication gives no min / max warnings", {
  a <- pb_sea_anova(rcb[-c(2, 20, 33), ], "Yield", "Genotype", "Block", env = "Env")
  expect_no_warning(x <- pb_classic_compare(a$models, "Genotype", "DMRT"))
  expect_false(any(grepl("Inf", x$stats[[4]])))
})
