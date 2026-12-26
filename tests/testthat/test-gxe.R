pin <- load_pinned()
rcb <- read.csv(file.path(repo_root, "reference/data/RCB_ME.csv"))
rcb$Block <- factor(rcb$Block)
two <- read.csv(file.path(repo_root, "reference/pbtools-port/inst/extdata/Two_stage.csv"))

test_that("pb_fw matches pinned values", {
  fw <- pb_fw(rcb, "Yield", "Genotype", "Env", "Block")
  expect_equal(fw$table$Slope, pin$gxe$fw$Slope, tolerance = 1e-6)
  expect_equal(fw$table$Mean, pin$gxe$fw$Mean, tolerance = 1e-6)
  expect_equal(fw$table$R2, pin$gxe$fw$R2, tolerance = 1e-6)
})

test_that("pb_er matches pinned values", {
  er <- pb_er(rcb, "Yield", "Genotype", "Env", "Block")
  expect_equal(er$table$Slope, pin$gxe$er$Slope, tolerance = 1e-6)
  expect_equal(er$table$`Deviation variance (s2di)`, pin$gxe$er$`Deviation variance (s2di)`, tolerance = 1e-6)
  expect_equal(er$anova$`Mean Sq`, pin$gxe$er_anova$`Mean Sq`, tolerance = 1e-5)
})

test_that("pb_shukla_gls matches pinned values", {
  cell <- data.frame(GEN = factor(two$Genotype), ENV = factor(two$Env), Y = two$Yield_Mean)
  sg <- pb_shukla_gls(cell)
  expect_equal(sg$Estimate, pin$gxe$shukla_gls$Estimate, tolerance = 1e-5)
  # bounds: against second derivatives of the REML likelihood taken numerically here. PBTools' own bounds are not used:
  # nlme computes them with noise and PBTools multiplies two intervals (see PORTING.md)
  X <- model.matrix(~ GEN + ENV, cell); g <- as.integer(cell$GEN)
  nll <- function(th) { w <- exp(-th)[g]; q <- qr(X * w); sum(th[g]) + sum(log(abs(diag(qr.R(q))))) + sum(qr.resid(q, cell$Y * w)^2) / 2 }
  H <- optimHess(log(sg$Estimate), nll, control = list(ndeps = rep(1e-3, nlevels(cell$GEN))))
  se <- sqrt(diag(solve(H)))
  expect_equal(sg$Lower, sg$Estimate * exp(-qnorm(0.975) * se), tolerance = 1e-3)
  expect_equal(sg$Upper, sg$Estimate * exp(qnorm(0.975) * se), tolerance = 1e-3)
  # the genotype that nlme takes as the reference makes no difference
  z <- cell; z$GEN <- factor(z$GEN, rev(levels(z$GEN))); r <- pb_shukla_gls(z)
  expect_equal(r$Upper[match(sg$Genotype, r$Genotype)], sg$Upper, tolerance = 1e-3)
})

test_that("pb_ammi matches pinned values", {
  am <- pb_ammi(rcb, "Yield", "Genotype", "Env", "Block")
  expect_equal(am$anova$`% of GxE`, pin$gxe$ammi_anova$`% of GxE`, tolerance = 1e-6)
  expect_equal(abs(am$scores$PC1), abs(pin$gxe$ammi_scores$PC1), tolerance = 1e-6)
  expect_equal(abs(am$scores$PC2), abs(pin$gxe$ammi_scores$PC2), tolerance = 1e-6)
})

test_that("pb_gge matches pinned values", {
  gg <- pb_gge(rcb, "Yield", "Genotype", "Env", "Block")
  expect_equal(gg$explained$`% explained`, pin$gxe$gge_explained$`% explained`, tolerance = 1e-6)
})

test_that("pb_gge partitions the singular values symmetrically by default, as PBTools (f = 0.5)", {
  s <- pb_gge(rcb, "Yield", "Genotype", "Env", "Block")$scores
  ss <- function(type, pc) sum(s[s$type == type, pc]^2)
  expect_equal(ss("GEN", "PC1"), ss("ENV", "PC1"), tolerance = 1e-8)
  expect_equal(ss("GEN", "PC2"), ss("ENV", "PC2"), tolerance = 1e-8)
  se <- pb_gge(rcb, "Yield", "Genotype", "Env", "Block", svp = "environment")$scores
  expect_false(isTRUE(all.equal(sum(se[se$type == "GEN", "PC1"]^2), sum(se[se$type == "ENV", "PC1"]^2))))
})
