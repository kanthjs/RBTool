pin <- load_pinned()
dc <- load_design_cases()
rcb <- read.csv(file.path(repo_root, "reference/data/RCB_ME.csv"))
rcb$Block <- factor(rcb$Block)
two <- read.csv(file.path(repo_root, "reference/pbtools-port/inst/extdata/Two_stage.csv"))

sea_cases <- list(
  list("RCB 11 sites, random", rcb, "Yield", "Genotype", "RCB", "Block", NULL, NULL, "Env", TRUE, FALSE),
  list("RCB 11 sites, fixed", rcb, "Yield", "Genotype", "RCB", "Block", NULL, NULL, "Env", FALSE, FALSE),
  list("Alpha-lattice, random", dc$al, "Y", "Geno", "Alpha", "Row", NULL, "Rep", NULL, TRUE, FALSE),
  list("Alpha-lattice, fixed", dc$al, "Y", "Geno", "Alpha", "Row", NULL, "Rep", NULL, FALSE, FALSE),
  list("Row-column 2 envs, random", dc$rc, "Y", "Geno", "RowCol", "Row", "Col", "Rep", "Env", TRUE, FALSE),
  list("Row-column, fixed", dc$rc1, "Y", "Geno", "RowCol", "Row", "Col", "Rep", NULL, FALSE, FALSE),
  list("Augmented RCB, fixed", dc$aug, "Y", "Entry", "AugRCB", "Block", NULL, NULL, NULL, FALSE, FALSE),
  list("Augmented RCB, random, checks excluded", dc$aug, "Y", "Entry", "AugRCB", "Block", NULL, NULL, NULL, TRUE, TRUE),
  list("Augmented latin square, fixed", dc$augls, "Y", "Entry", "AugLS", "Row", "Col", NULL, NULL, FALSE, FALSE),
  list("Augmented latin square, random, checks excluded", dc$augls, "Y", "Entry", "AugLS", "Row", "Col", NULL, NULL, TRUE, TRUE),
  list("Latinized alpha, random", dc$al, "Y", "Geno", "LatinAlpha", "Row", NULL, "Rep", NULL, TRUE, FALSE),
  list("Latinized row-column, fixed", dc$rcl, "Y", "Geno", "LatinRowCol", "Row", "Col", "Rep", NULL, FALSE, FALSE)
)

# The pinned values come from Windows. lme4 stops its search at slightly different points on other systems (Linux on
# GitHub: means differ by up to 1e-5 and variances by up to 5e-4 of their size), so the tolerances are 1e-4 and 1e-3.
for (i in seq_along(sea_cases)) {
  local({
    x <- sea_cases[[i]]
    ref <- pin$sea[[i]]
    test_that(paste("pb_sea matches pinned values:", x[[1]]), {
      e <- pb_sea(x[[2]], x[[3]], x[[4]], x[[5]], x[[6]], x[[7]], x[[8]], x[[9]], random = x[[10]], exclude_check = x[[11]])
      expect_equal(e$summary$`Error variance`, ref$summary$`Error variance`, tolerance = 1e-3)
      expect_equal(e$means$Mean, ref$means$Mean, tolerance = 1e-4)
      if (x[[10]]) {
        expect_equal(e$summary$Heritability, ref$summary$Heritability, tolerance = 1e-3)
        expect_equal(e$lrt$Chisq, ref$lrt$Chisq, tolerance = 1e-3)
      } else {
        expect_equal(e$means$SE, ref$means$SE, tolerance = 1e-4)
      }
    })
  })
}

test_that("pb_descriptive matches pinned values", {
  rcb_na <- rcb; rcb_na$Yield[c(3, 50, 51)] <- NA
  d1 <- pb_descriptive(rcb_na, "Yield", "Env")
  d2 <- pb_descriptive(rcb_na, "Yield")
  d3 <- pb_descriptive(two, names(two)[sapply(two, is.numeric)][1])

  expect_equal(d1, pin$desc$env, tolerance = 1e-10)
  expect_equal(d2, pin$desc$all, tolerance = 1e-10)
  expect_equal(d3, pin$desc$two, tolerance = 1e-10)
})

test_that("pb_pairwise matches pinned values for Tukey and Dunnett (multcomp & emmeans)", {
  e <- pb_sea(dc$rc1, "Y", "Geno", "RowCol", "Row", "Col", "Rep", random = FALSE)
  for (ty in c("Tukey", "Dunnett")) {
    pw_mc <- pb_pairwise(e$models, "Geno", ty, 0.05, control = "G01", method = "multcomp", seed = 1)
    pw_em <- pb_pairwise(e$models, "Geno", ty, 0.05, control = "G01", all = TRUE)
    ref <- pin$pairwise[[ty]]

    expect_equal(pw_mc$table$Difference, ref$mc$Difference, tolerance = 1e-6)
    expect_equal(pw_mc$table$Lower, ref$mc$Lower, tolerance = 1e-3)
    expect_equal(pw_mc$table$Upper, ref$mc$Upper, tolerance = 1e-3)
    # the default intervals have the error df since 2026-12-26; the pinned ones the normal distribution, so they are narrower
    expect_equal(pw_em$table[1:4], ref$em[1:4], tolerance = 1e-6)
    expect_true(all(pw_em$table$Lower < ref$em$Lower & pw_em$table$Upper > ref$em$Upper))
    expect_true(all(ref$em$Significant[pw_em$table$Significant]))
    # the letters are ordered by mean since 2026-12-26 (the pinned ones by name): pairs that shared a letter still do
    share <- function(l) { l <- l[order(l$Genotype), ]; g <- strsplit(l$Group, ""); outer(seq_along(g), seq_along(g), Vectorize(function(i, j) any(g[[i]] %in% g[[j]]))) }
    if (ty == "Tukey") { expect_setequal(pw_em$letters$Genotype, ref$letters$Genotype); expect_true(all(share(pw_em$letters) | !share(ref$letters))) }
    else expect_null(pw_em$letters)
  }
})
