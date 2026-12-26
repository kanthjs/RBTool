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

# The pinned values come from Windows. lme4 stops its search at slightly different points on other systems (Linux on
# GitHub: means differ by up to 1e-5 and variances by up to 5e-4 of their size), so the tolerances are 1e-4 and 1e-3.
for (i in seq_along(met_cases)) {
  local({
    x <- met_cases[[i]]
    ref <- pin$one_stage[[i]]
    test_that(paste("pb_one_stage matches pinned values:", x[[1]]), {
      e <- pb_one_stage(x[[2]], x[[3]], x[[4]], x[[5]], x[[6]], x[[7]], x[[8]], x[[9]], random = x[[10]])
      expect_equal(e$geno$Mean, ref$geno$Mean, tolerance = 1e-4)
      if (!x[[10]]) expect_equal(e$geno$SE, ref$geno$SE, tolerance = 1e-4)
      expect_equal(e$varcomp$Variance, ref$varcomp$Variance, tolerance = 1e-3)
      expect_equal(e$lrt$Chisq, ref$lrt$Chisq, tolerance = 1e-3)
      expect_equal(e$genoenv$Mean, ref$genoenv$Mean, tolerance = 1e-4)
      if (x[[10]]) {   # the pinned values follow PBTools, which divides the error by the number of environments twice
        h <- vapply(x[[3]], function(tr) { v <- e$varcomp[e$varcomp$Trait == tr, ]; v <- setNames(v$Variance, v$Group); i <- e$info[e$info$Trait == tr, ]
          g <- v[[x[[4]]]]; ge <- v[[paste0(x[[4]], ":", x[[5]])]] / i$Environments
          c(g / (g + ge + v[["Residual"]] / i$`Plots per genotype`), g / (g + ge + v[["Residual"]] / (i$`Plots per genotype` * i$Environments))) }, c(0, 0))
        expect_equal(e$info$Heritability, unname(h[1, ]), tolerance = 1e-10)
        expect_equal(unname(h[2, ]), ref$info$Heritability, tolerance = 1e-3)
      }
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

test_that("pb_two_stage sets a negative GxE variance to 0, as PBTools", {
  big <- two; big$Yield_sigma2 <- big$Yield_sigma2 * 50   # pooled error variance > residual
  e <- pb_two_stage(big, "Yield_Mean", "Yield_StdErrMean", "Yield_sigma2", "Yield_No.rep", "Genotype", "Env",
                    weight = "none", random = TRUE)
  vc <- e$varcomp; inf <- e$info
  pooled <- inf$`Pooled error variance`; s2g <- vc$Variance[vc$Group == "Genotype"]
  expect_lt(vc$Variance[vc$Group == "Residual"], pooled)
  h2 <- s2g / (s2g + pooled / (inf$`Reps (harmonic mean over environments)` * inf$Environments))
  expect_equal(inf$Heritability, h2, tolerance = 1e-10)
  expect_true(inf$Heritability >= 0 && inf$Heritability <= 1)
})

test_that("one-stage heritability equals metan's entry-mean heritability", {
  for (tr in c("Yield", "Y2")) {
    d <- rcb; set.seed(3); g <- as.integer(factor(d$Genotype))
    d$Y2 <- 50 + 4 * rnorm(15)[g] + rnorm(nrow(d), 0, 6)   # a trait with a clear genetic variance
    o <- pb_one_stage(d, tr, "Genotype", "Env", "RCB", "Block", random = TRUE)
    expect_equal(o$info$`Plots per genotype`, 33)
    w <- pb_waasb(d, tr, "Genotype", "Env", "Block")$estimates
    expect_equal(o$info$Heritability, w$Values[w$Parameters == "h2mg"], tolerance = 0.01)
  }
})

test_that("two-stage weights with the GxE variance", {
  s1 <- pb_stage1(rcb, "Yield", "Genotype", "RCB", "Block", env = "Env")
  expect_equal(s1$VarMean, s1$ErrorVariance / s1$Reps, tolerance = 1e-6)      # complete blocks
  part <- function(x, g) x$varcomp$Variance[x$varcomp$Group == g]
  e <- pb_two_stage(s1, weight = "gxe"); o <- pb_one_stage(rcb, "Yield", "Genotype", "Env", "RCB", "Block")
  s2ge <- part(e, "Genotype:Env"); expect_equal(s2ge, part(o, "Genotype:Env"), tolerance = 0.02)
  expect_equal(e$geno$Genotype[which.max(e$geno$Mean)], "GEN14")              # as one-stage; GEN10 with 1 / SE^2
  # environments fixed or random give the same genotype means in balanced data: check with weighted least squares
  w <- 1 / (s2ge + s1$VarMean); m <- lm(Mean ~ Env + Genotype, s1, weights = w); b <- c(0, coef(m)[grep("^Genotype", names(coef(m)))])
  expect_equal(e$geno$Mean - e$geno$Mean[1], unname(b), tolerance = 1e-4)
  expect_equal(summary(m)$sigma^2, 1, tolerance = 1e-3)                       # the residual variance is what the weights say
  r <- pb_two_stage(s1, weight = "gxe", random = TRUE)
  expect_equal(r$info$Heritability, part(r, "Genotype") / (part(r, "Genotype") + part(r, "Genotype:Env") / 11 + r$info$`Pooled error variance` / 33), tolerance = 1e-6)

  # equal precision everywhere: as without weights; no GxE: weights by precision alone; a site without error: finite
  q <- s1; q$VarMean <- 30000
  expect_equal(pb_two_stage(q, weight = "gxe")$geno$Mean, pb_two_stage(q)$geno$Mean, tolerance = 1e-6)
  set.seed(4); z <- s1; z$Mean <- rep(rnorm(15, 0, 300), 11) + rnorm(165, 0, 0.5 * sqrt(z$VarMean)); z$SE <- sqrt(z$VarMean)
  x <- pb_two_stage(z, weight = "gxe"); expect_equal(part(x, "Genotype:Env"), 0)
  expect_equal(x$geno$Mean, pb_two_stage(z, weight = "stderr")$geno$Mean, tolerance = 1e-3)
  q <- s1; q$VarMean[q$Env == "E1"] <- 0; expect_true(all(is.finite(pb_two_stage(q, weight = "gxe")$geno$Mean)))
  # a table without VarMean (from another program) uses SE^2; missing variances give a plain message
  q <- s1; q$VarMean <- NULL; expect_equal(pb_two_stage(q, weight = "gxe")$geno$Mean, e$geno$Mean, tolerance = 0.02)
  q <- s1; q$VarMean[3] <- NA; expect_error(pb_two_stage(q, weight = "gxe"), "Use no weights", fixed = TRUE)
})

test_that("a genotype with missing plots has a larger variance of its stage-1 mean", {
  d <- rcb; d$Yield[d$Env == "E1" & d$Genotype == "GEN2" & d$Block != 1] <- NA
  s1 <- pb_stage1(d, "Yield", "Genotype", "RCB", "Block", env = "Env"); e1 <- s1[s1$Env == "E1", ]
  expect_equal(e1$Genotype[which.max(e1$VarMean)], "GEN2"); expect_gt(max(e1$VarMean) / median(e1$VarMean), 2)
  expect_silent(x <- pb_two_stage(s1, weight = "gxe")); expect_equal(nrow(x$geno), 15)
})

test_that("two-stage results carry the name of the trait", {
  s1 <- pb_stage1(rcb, "Yield", "Genotype", "RCB", "Block", env = "Env")
  for (rnd in c(TRUE, FALSE)) { x <- pb_two_stage(s1, weight = "gxe", random = rnd)
    for (k in c("info", "varcomp", "lrt", "geno", "env", "diag", "descriptive")) if (!is.null(x[[k]])) expect_equal(unique(as.character(x[[k]]$Trait)), "Yield") }
  expect_named(x$models, "Yield"); expect_equal(unique(pb_pairwise(x$models, "Genotype", "Tukey")$letters$Model), "Yield")
  # a table from elsewhere keeps the name of its column
  attr(s1, "trait") <- NULL; expect_equal(pb_two_stage(s1)$geno$Trait[1], "Mean")
})
