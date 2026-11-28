pin <- load_pinned()
dc <- load_design_cases()
rcb <- read.csv(file.path(repo_root, "reference/data/RCB_ME.csv"))
rcb$Block <- factor(rcb$Block)
two <- read.csv(file.path(repo_root, "reference/pbtools-port/inst/extdata/Two_stage.csv"))
multi <- read.csv(file.path(repo_root, "reference/pbtools-port/inst/extdata/RCB_Multi.csv"))
rcx <- read.csv(file.path(repo_root, "prototype/app/examples/rowcol_2env.csv"))

met_cases <- list(
  list("One-stage RCB 11 sites, fixed", rcb, "Yield", "Genotype", "Env", "RCB", "Block", NULL, NULL, FALSE),
  list("One-stage RCB 11 sites, random", rcb, "Yield", "Genotype", "Env", "RCB", "Block", NULL, NULL, TRUE),
  list("One-stage RCB 2 sites 2 traits, random", multi, c("Y1", "Y2"), "Gen", "Site", "RCB", "Blk", NULL, NULL, TRUE),
  list("One-stage row-column 2 envs, fixed", dc$rc, "Y", "Geno", "Env", "RowCol", "Row", "Col", "Rep", FALSE),
  list("One-stage row-column (app example), random", rcx, "Y", "Geno", "Env", "RowCol", "Row", "Col", "Rep", TRUE)
)

for (i in seq_along(met_cases)) {
  local({
    x <- met_cases[[i]]
    ref <- pin$one_stage[[i]]
    test_that(paste("pb_one_stage matches pinned values:", x[[1]]), {
      e <- pb_one_stage(x[[2]], x[[3]], x[[4]], x[[5]], x[[6]], x[[7]], x[[8]], x[[9]], random = x[[10]])
      expect_equal(e$geno$Mean, ref$geno$Mean, tolerance = 1e-6)
      if (!x[[10]]) expect_equal(e$geno$SE, ref$geno$SE, tolerance = 1e-6)
      expect_equal(e$varcomp$Variance, ref$varcomp$Variance, tolerance = 1e-5)
      expect_equal(e$lrt$Chisq, ref$lrt$Chisq, tolerance = 1e-5)
      expect_equal(e$genoenv$Mean, ref$genoenv$Mean, tolerance = 1e-6)
      if (x[[10]]) expect_equal(e$info$Heritability, ref$info$Heritability, tolerance = 1e-6)
    })
  })
}

two_cases <- list(
  list("Two-stage, no weight, fixed", "none", FALSE),
  list("Two-stage, no weight, random", "none", TRUE),
  list("Two-stage, 1/SE^2, fixed", "stderr", FALSE),
  list("Two-stage, 1/SE^2, random", "stderr", TRUE)
)

for (i in seq_along(two_cases)) {
  local({
    x <- two_cases[[i]]
    ref <- pin$two_stage[[i]]
    test_that(paste("pb_two_stage matches pinned values:", x[[1]]), {
      e <- pb_two_stage(two, "Yield_Mean", "Yield_StdErrMean", "Yield_sigma2", "Yield_No.rep", "Genotype", "Env",
                        weight = x[[2]], random = x[[3]])
      expect_equal(e$geno$Mean, ref$geno$Mean, tolerance = 1e-6)
      if (!x[[3]]) expect_equal(e$geno$SE, ref$geno$SE, tolerance = 1e-6)
      expect_equal(e$varcomp$Variance, ref$varcomp$Variance, tolerance = 1e-5)
      if (x[[3]]) expect_equal(e$info$Heritability, ref$info$Heritability, tolerance = 1e-6)
    })
  })
}
