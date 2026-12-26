# Fixed-effect analyses (pb_sea_anova, pb_combined_anova) and LSD / DMRT, against the same quantities worked out
# from stats::lm and the textbook formulas instead of from pinned output.
rcb <- read.csv(file.path(repo_root, "prototype/app/examples/rcb_11sites.csv"))
gaps <- rcb
gaps$Yield[c(2, 40, 77, 130, 300, 451)] <- NA

site_fit <- function(data, e) {
  d <- data[data$Env == e & !is.na(data$Yield), ]
  d$G <- factor(d$Genotype)
  d$B <- factor(d$Block)
  list(d = d, m = lm(Yield ~ B + G, d))
}

test_that("pb_sea_anova: F, CV, LSD and means of a complete RCBD", {
  r <- pb_sea_anova(rcb, "Yield", "Genotype", "Block", "Env")
  for (e in c("E1", "E2", "E11")) {
    f <- site_fit(rcb, e)
    a <- anova(f$m)
    mse <- a["Residuals", "Mean Sq"]
    s <- r$summary[r$summary$Environment == e, ]
    expect_equal(s$`F (genotype)`, a["G", "F value"])
    expect_equal(s$`P (genotype)`, a["G", "Pr(>F)"])
    expect_equal(s$`CV (%)`, 100 * sqrt(mse) / mean(f$d$Yield))
    expect_equal(s$`LSD (5%)`, qt(0.975, a["Residuals", "Df"]) * sqrt(2 * mse / 3))
    m <- r$means[r$means$Environment == e, ]
    raw <- tapply(f$d$Yield, f$d$G, mean)
    expect_equal(m$Mean, as.numeric(raw[m$Genotype]))
    expect_equal(m$SE, rep(sqrt(mse / 3), nrow(m)))
  }
})

test_that("pb_sea_anova: with missing plots genotype is adjusted for blocks", {
  r <- pb_sea_anova(gaps, "Yield", "Genotype", "Block", "Env")
  for (e in unique(gaps$Env[is.na(gaps$Yield)])) {
    f <- site_fit(gaps, e)
    s <- r$summary[r$summary$Environment == e, ]
    expect_equal(s$`F (genotype)`, drop1(f$m, test = "F")["G", "F value"])
    expect_equal(s$`N used`, nrow(f$d))
  }
})

test_that("pb_combined_anova: error terms with environments random and fixed", {
  d <- transform(rcb, G = factor(Genotype), E = factor(Env), B = factor(Block))
  a <- anova(lm(Yield ~ E + E:B + G + G:E, d))
  ms <- setNames(a$`Mean Sq`, rownames(a))
  rnd <- pb_combined_anova(rcb, "Yield", "Genotype", "Env", "Block", env_random = TRUE)
  fix <- pb_combined_anova(rcb, "Yield", "Genotype", "Env", "Block", env_random = FALSE)
  expect_equal(rnd$anova$`F value`[1:4],
               unname(c(ms["E"] / ms["E:B"], ms["E:B"] / ms["Residuals"], ms["G"] / ms["E:G"], ms["E:G"] / ms["Residuals"])))
  expect_equal(fix$anova$`F value`[1:4], unname(ms[c("E", "E:B", "G", "E:G")] / ms["Residuals"]))
  expect_equal(rnd$anova$Df[rnd$anova$Source == "Total"], nrow(rcb) - 1)
  # 33 plots per genotype; the LSD uses the same error term as the genotype F test
  expect_equal(rnd$info$`LSD (5%)`, unname(qt(0.975, a["E:G", "Df"]) * sqrt(2 * ms["E:G"] / 33)))
  expect_equal(fix$info$`LSD (5%)`, unname(qt(0.975, a["Residuals", "Df"]) * sqrt(2 * ms["Residuals"] / 33)))
})

test_that("Tukey half-width is the studentized range on the ANOVA models", {
  r <- pb_sea_anova(rcb[rcb$Env == "E2", ], "Yield", "Genotype", "Block")
  m <- r$models[[1]]
  p <- pb_pairwise(r$models, "Genotype", "Tukey", all = TRUE)
  hw <- qtukey(0.95, 15, m$df.residual) * sigma(m) / sqrt(3)
  expect_equal((p$table$Upper - p$table$Lower) / 2, rep(hw, choose(15, 2)))
  expect_setequal(p$letters$Genotype, unique(rcb$Genotype))
})

test_that("LSD letters agree with the t tests and DMRT with Duncan's ranges", {
  r <- pb_sea_anova(rcb[rcb$Env == "E2", ], "Yield", "Genotype", "Block")
  m <- r$models[[1]]
  df <- m$df.residual
  lsd <- pb_classic_compare(r$models, "Genotype", "LSD")$letters
  mu <- setNames(lsd$Mean, lsd$Genotype)
  grp <- setNames(strsplit(lsd$Group, ""), lsd$Genotype)
  pairs <- combn(lsd$Genotype, 2)
  shares <- apply(pairs, 2, function(k) length(intersect(grp[[k[1]]], grp[[k[2]]])) > 0)
  ns <- apply(pairs, 2, function(k) abs(mu[k[1]] - mu[k[2]])) <= qt(0.975, df) * sigma(m) * sqrt(2 / 3)
  expect_equal(shares, unname(ns))
  duncan <- range(qtukey(0.95^(1:14), 2:15, df)) * sigma(m) / sqrt(3)
  got <- pb_classic_compare(r$models, "Genotype", "DMRT")$stats[["Critical range (2 to p means)"]]
  expect_equal(got, sprintf("%.4g to %.4g", duncan[1], duncan[2]))
})

test_that("LSD and DMRT refuse mixed models", {
  r <- pb_sea(rcb[rcb$Env == "E2", ], "Yield", "Genotype", "RCB", "Block")
  expect_error(pb_classic_compare(r$models, "Genotype", "LSD"), "Standard ANOVA")
})

test_that("Tukey letters start at the highest mean and agree with the significant pairs", {
  mixed <- pb_sea(rcb, "Yield", "Genotype", "RCB", "Block", env = "Env", random = FALSE)
  for (r in list(pb_sea_anova(rcb, "Yield", "Genotype", "Block", env = "Env"), mixed)) {
    p <- pb_pairwise(r$models, "Genotype", "Tukey", all = TRUE); several <- 0
    for (k in unique(p$letters$Model)) {
      l <- p$letters[p$letters$Model == k, ]; d <- p$table[p$table$Model == k, ]
      expect_false(is.unsorted(-l$Mean)); expect_match(l$Group[1], "^a")
      g <- strsplit(l$Group, ""); first <- unique(unlist(g)); expect_equal(first, letters[seq_along(first)])
      several <- several + (length(first) > 1)
      i <- match(d$`Genotype i`, l$Genotype); j <- match(d$`Genotype j`, l$Genotype)
      expect_equal(d$Difference, l$Mean[i] - l$Mean[j], tolerance = 1e-6)
      expect_equal(mapply(function(a, b) !any(g[[a]] %in% g[[b]]), i, j), d$Significant)
    }
    expect_gt(several, 3)   # the data have sites with more than one group
  }
})
