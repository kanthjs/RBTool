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
  # nlme takes these bounds from second derivatives by finite differences: they move by 5-10% with the system or the step
  expect_equal(sg$Lower, pin$gxe$shukla_gls$Lower, tolerance = 0.15)
  expect_equal(sg$Upper, pin$gxe$shukla_gls$Upper, tolerance = 0.15)
  expect_true(all(sg$Lower < sg$Estimate & sg$Estimate < sg$Upper))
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
