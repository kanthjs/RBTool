# Stability analyses against the published formulas computed directly from the genotype x environment cell means.
rcb <- read.csv(file.path(repo_root, "prototype/app/examples/rcb_11sites.csv"))
M <- tapply(rcb$Yield, list(rcb$Genotype, rcb$Env), mean)
p <- nrow(M)
q <- ncol(M)
r <- 3
Z <- M - outer(rowMeans(M), colMeans(M), "+") + mean(M) # interaction effects
W <- rowSums(Z^2)
err <- anova(lm(Yield ~ Env + Env:factor(Block) + Genotype + Genotype:Env, rcb))["Residuals", ]
by_geno <- function(tab) tab[match(rownames(M), tab$Genotype), ]

test_that("Eberhart-Russell: slope, s2di and their tests", {
  t <- by_geno(pb_er(rcb, "Yield", "Genotype", "Env", "Block")$table)
  I <- colMeans(M) - mean(M)
  b <- drop(M %*% I) / sum(I^2)
  dev <- rowSums((M - rowMeans(M) - outer(b, I))^2) / (q - 2)
  expect_equal(t$Slope, unname(b))
  expect_equal(t$`Deviation variance (s2di)`, unname(dev - err$`Mean Sq` / r))
  expect_equal(t$`F (s2di = 0)`, unname(dev * r / err$`Mean Sq`), tolerance = 1e-6)
  # b = 1 is tested as in lm(); metan's test with the pooled error stays in its own column
  se <- vapply(rownames(M), function(g) summary(lm(M[g, ] ~ I))$coefficients[2, 2], 0)
  expect_equal(t$`t (b1 = 1)`, unname((b - 1) / se), tolerance = 1e-6)
  expect_equal(t$`p (b1 = 1)`, unname(2 * pt(-abs(b - 1) / se, q - 2)), tolerance = 1e-6)
  expect_equal(t$`p (pooled error)`, unname(2 * pt(-abs(b - 1) / sqrt(err$`Mean Sq` / r / sum(I^2)), err$Df)), tolerance = 1e-6)
})

test_that("Shukla (1972) stability variance", {
  t <- by_geno(pb_shukla(rcb, "Yield", "Genotype", "Env", "Block")$table)
  s <- p / ((p - 2) * (q - 1)) * W - sum(W) / ((p - 1) * (p - 2) * (q - 1))
  expect_equal(t$`Shukla variance`, unname(s))
})

test_that("AMMI: Gollob degrees of freedom, scores and ASV from the SVD of the interaction", {
  x <- pb_ammi(rcb, "Yield", "Genotype", "Env", "Block")
  s <- svd(Z)
  k <- min(p, q) - 1
  pc <- x$anova[grepl("^PC", x$anova$Source), ]
  expect_equal(pc$Df, p + q - 1 - 2 * seq_len(k))
  expect_equal(pc$`Sum Sq`, r * s$d[seq_len(k)]^2)
  g <- x$scores[x$scores$type == "GEN", ]
  g <- g[match(rownames(M), g$Name), ]
  score <- s$u[, 1:2] %*% diag(sqrt(s$d[1:2]))
  expect_equal(abs(c(g$PC1, g$PC2)), abs(as.numeric(score)))
  asv <- sqrt((s$d[1]^2 / s$d[2]^2 * score[, 1])^2 + score[, 2]^2)
  expect_equal(x$asv$ASV[match(rownames(M), x$asv$Genotype)], asv)
})

test_that("GGE: variance explained from the environment-centred means", {
  x <- pb_gge(rcb, "Yield", "Genotype", "Env", "Block")
  d2 <- svd(sweep(M, 2, colMeans(M)))$d^2
  expect_equal(x$explained$`% explained`[1:4], (100 * d2 / sum(d2))[1:4], tolerance = 1e-3)
})

test_that("WAASB: weighted absolute scores of the BLUP interaction matrix, and the direction of the trait", {
  d <- pb_gxe_data(rcb, "Yield", "Genotype", "Env", "Block")
  m <- suppressMessages(lme4::lmer(Y ~ ENV + ENV:REP + (1 | GEN) + (1 | GEN:ENV), d))
  u <- lme4::ranef(m)$`GEN:ENV`
  k <- do.call(rbind, strsplit(rownames(u), ":"))
  B <- tapply(u[[1]], list(k[, 1], k[, 2]), sum)
  s <- svd(B)
  n <- min(dim(B)) - 1
  ev <- s$d[1:n]^2 / sum(s$d[1:n]^2)
  want <- drop(abs(s$u[, 1:n] %*% diag(sqrt(s$d[1:n]))) %*% ev)
  hi <- pb_waasb(rcb, "Yield", "Genotype", "Env", "Block")$table
  lo <- pb_waasb(rcb, "Yield", "Genotype", "Env", "Block", higher = FALSE)$table
  expect_equal(hi$WAASB[match(rownames(B), hi$Genotype)], want, tolerance = 1e-5)
  expect_equal(cor(hi$Mean, hi$`Mean (0-100)`), 1)
  expect_equal(cor(lo$Mean, lo$`Mean (0-100)`), -1)
})

test_that("multi-trait selection keeps names, selects the asked share and respects 'lower is better'", {
  mz <- read.csv(file.path(repo_root, "prototype/app/examples/maize_ge2.csv"))
  x <- pb_multi_trait(mz, c("KW", "PH", "TKW"), "GEN", "ENV", "REP", lower = "PH", si = 20, mgidi_on = "means")
  expect_setequal(x$mgidi_table$Genotype, unique(mz$GEN))
  expect_setequal(x$mtsi_table$Genotype, unique(mz$GEN))
  expect_equal(sum(x$mgidi_table$Selected == "yes"), 3) # 20% of 13
  expect_equal(x$mgidi_dif$sense[x$mgidi_dif$VAR == "PH"], "decrease")
  expect_true(all(x$mgidi_dif$sense[x$mgidi_dif$VAR != "PH"] == "increase"))
  expect_error(pb_multi_trait(mz, "KW", "GEN", "ENV", "REP"), "at least two traits")
})

test_that("GxE analyses refuse incomplete genotype x environment tables", {
  hole <- rcb[!(rcb$Genotype == "GEN1" & rcb$Env == "E1"), ]
  expect_error(pb_fw(hole, "Yield", "Genotype", "Env", "Block"), "every environment")
  expect_error(pb_fw(rcb[rcb$Env %in% c("E1", "E2"), ], "Yield", "Genotype", "Env", "Block"), "three environments")
})

test_that("the stability table gives each genotype its own ASV when names mix upper and lower case", {
  skip_if(Sys.getlocale("LC_COLLATE") %in% c("C", "POSIX", "C.UTF-8"), "sort order is C")
  d <- rcb[rcb$Genotype %in% paste0("GEN", 1:6), ]
  d$Genotype <- c("RD6", "kdml105", "IR64", "azucena", "Basmati", "cp1")[as.integer(sub("GEN", "", d$Genotype))]
  s <- pb_stability_stats(d, "Yield", "Genotype", "Env", "Block")$table
  a <- pb_ammi(d, "Yield", "Genotype", "Env", "Block")$asv
  expect_equal(s$`AMMI stability value (ASV)`, a$ASV[match(s$Genotype, a$Genotype)])
  w <- pb_waasb(d, "Yield", "Genotype", "Env", "Block")$table
  expect_equal(s$WAASB, w$WAASB[match(s$Genotype, w$Genotype)])
  m <- tapply(d$Yield, d$Genotype, mean); expect_equal(s$Mean, as.numeric(m[s$Genotype]))
})

test_that("genotypes called T1, T2, ... keep their names in the MGIDI contributions", {
  mz <- read.csv(file.path(repo_root, "prototype/app/examples/maize_ge2.csv"))
  mz$GEN <- sub("H", "T", mz$GEN)
  mz$ENV[mz$ENV == mz$ENV[1]] <- "TT2"   # the next names tried are taken too
  x <- pb_multi_trait(mz, c("KW", "ED", "PH"), "GEN", "ENV", "REP", lower = "PH", mgidi_on = "means")
  expect_setequal(x$mgidi_contri$GEN, unique(mz$GEN))
  expect_setequal(x$mgidi_dif$VAR, c("KW", "ED", "PH")); expect_setequal(x$mtsi_dif$VAR, c("KW", "ED", "PH"))
})

test_that("AMMI: F_R test of the terms, and a Total row that counts the interaction once", {
  x <- pb_ammi(rcb, "Yield", "Genotype", "Env", "Block")
  a <- x$anova
  pc <- a[grepl("^PC", a$Source), ]
  ss <- r * svd(Z)$d[1:10]^2
  k <- 1:10
  df <- (p - k) * (q - k)
  f <- vapply(k, function(i) sum(ss[i:10]), 0) / df / err$`Mean Sq`
  expect_equal(pc$`Df of F_R`, df)
  expect_equal(pc$`F value`, f)
  expect_equal(pc$`Pr(>F)`, pf(f, df, err$Df, lower.tail = FALSE))
  ge <- a[a$Source == "GEN:ENV", ]
  expect_equal(c(pc$`F value`[1], pc$`Df of F_R`[1]), c(ge$`F value`, ge$Df)) # PC1: the whole interaction
  expect_equal(x$n_sig, 7)
  tot <- a[a$Source == "Total", ]
  expect_equal(tot$Df, nrow(rcb) - 1)
  expect_equal(tot$`Sum Sq`, sum((rcb$Yield - mean(rcb$Yield))^2))
})

test_that("AMMI and the stability statistics run when fewer than two AMMI terms are significant", {
  set.seed(5)
  d <- expand.grid(R = 1:2, G = paste0("G", 1:5), E = paste0("E", 1:4))
  d$Y <- 50 + rnorm(40, 0, 3)
  s <- pb_stability_stats(d, "Y", "G", "E", "R")$table
  a <- pb_ammi(d, "Y", "G", "E", "R")
  expect_equal(a$n_sig, 0)
  expect_equal(s$Genotype, paste0("G", 1:5))
  expect_false(anyNA(s))
  expect_equal(s$`AMMI stability value (ASV)`, a$asv$ASV[match(s$Genotype, a$asv$Genotype)])
})

test_that("the stability table has the values and ranks of metan::ge_stats", {
  d <- pb_gxe_data(rcb, "Yield", "Genotype", "Env", "Block")
  levels(d$GEN) <- sprintf("G%02d", seq_len(nlevels(d$GEN)))   # both sort orders of metan are the same
  m <- as.data.frame(suppressWarnings(suppressMessages(metan::ge_stats(d, ENV, GEN, REP, Y, verbose = FALSE)))$Y)
  s <- pb_stability_stats(d, "Y", "GEN", "ENV", "REP")
  # ge_stats has prob = 0.05 for Annicchiarico; the engine has metan::Annicchiarico's own default, z = 0.674
  w <- as.data.frame(suppressMessages(metan::Annicchiarico(d, ENV, GEN, REP, Y, verbose = FALSE))$Y$general)
  m$Wi_g <- w$Wi[match(as.character(m$GEN), as.character(w$GEN))]; m$Wi_g_R <- rank(-m$Wi_g)
  P <- 100 * sweep(M, 2, colMeans(M), "/"); wi <- rowMeans(P) - stats::qnorm(0.75) * apply(P, 1, sd)
  a <- pb_stability_stats(rcb, "Yield", "Genotype", "Env", "Block")$table
  expect_equal(a$`Annicchiarico Wi (%)`, unname(wi[a$Genotype]))
  col <- c("Y", "CV", "Ecoval", "Shukla", "bij", "Sij", "R2", "Wi_g", "Pi_a", "ASV", "WAASB")
  rk <- c("Y_R", "Ecoval_R", "Shukla_R", "Wi_g_R", "Pi_a_R", "ASV_R")
  o <- match(s$table$Genotype, as.character(m$GEN))
  expect_equal(unname(as.matrix(s$table[-1])), unname(as.matrix(m[o, col])))
  expect_equal(unname(as.matrix(s$ranks[-1])), unname(as.matrix(m[o, rk])))
})

test_that("GGE: the F test of the interaction is that of the analysis of variance, also with missing plots", {
  for (d in list(rcb, rcb[-c(3, 50, 200), ])) {
    x <- pb_gge(d, "Yield", "Genotype", "Env", "Block")
    a <- anova(lm(Yield ~ Env + Env:factor(Block) + Genotype + Genotype:Env, d))["Env:Genotype", ]
    expect_equal(x$gxe_test$F, a$`F value`)
    expect_equal(x$gxe_test$p, a$`Pr(>F)`)
  }
  expect_equal(unname(x$cell[rownames(M), "E7"]), as.numeric(tapply(d$Yield[d$Env == "E7"], d$Genotype[d$Env == "E7"], mean)[rownames(M)]))
})

test_that("small values (a harvest index) give the same GGE percentages and AMMI tests as large ones", {
  small <- rcb; small$Yield <- rcb$Yield * 1e-5
  g <- pb_gge(small, "Yield", "Genotype", "Env", "Block")
  expect_equal(g$explained, pb_gge(rcb, "Yield", "Genotype", "Env", "Block")$explained, tolerance = 1e-6)
  expect_equal(sum(g$explained$`% explained`), 100, tolerance = 1e-3); expect_equal(g$model$Y$varexpl, g$explained$`% explained`)
  a <- pb_ammi(small, "Yield", "Genotype", "Env", "Block"); b <- pb_ammi(rcb, "Yield", "Genotype", "Env", "Block")
  expect_equal(a$anova$`F value`, b$anova$`F value`, tolerance = 1e-6); expect_equal(a$asv$`Rank: ASV`, b$asv$`Rank: ASV`)
})

test_that("missing plots: tests of AMMI and Eberhart-Russell use the real plots, and all methods the same means", {
  set.seed(2); d <- rcb[-c(sample(which(rcb$Block == 3), 70), sample(which(rcb$Block == 2 & rcb$Env == "E4"), 5)), ]; d <- rbind(d, rcb[rcb$Env == "E4" & rcb$Block == 3, ]); d <- unique(d); stopifnot(all(table(d$Genotype, d$Env) > 0))
  a <- pb_ammi(d, "Yield", "Genotype", "Env", "Block")$anova; ge <- a[a$Source == "GEN:ENV", ]; pc <- a[grepl("^PC", a$Source), ]
  expect_equal(c(pc$`F value`[1], pc$`Pr(>F)`[1]), c(ge$`F value`, ge$`Pr(>F)`)); expect_equal(sum(pc$`Sum Sq`), ge$`Sum Sq`)
  er <- anova(lm(Yield ~ Env + Env:factor(Block) + Genotype + Genotype:Env, d))["Residuals", ]
  x <- pb_er(d, "Yield", "Genotype", "Env", "Block"); m <- tapply(d$Yield, list(d$Genotype, d$Env), mean); I <- colMeans(m) - mean(m)
  dev <- vapply(rownames(m), function(g) deviance(lm(m[g, ] ~ I)), 0) / (q - 2); nh <- 1 / mean(1 / table(d$Genotype, d$Env)); o <- match(rownames(m), x$table$Genotype)
  expect_equal(x$table$`Deviation variance (s2di)`[o], unname(dev - er$`Mean Sq` / nh)); expect_equal(x$table$`F (s2di = 0)`[o], unname(dev * nh / er$`Mean Sq`))
  expect_equal(x$table$`p (s2di = 0)`[o], unname(pf(dev * nh / er$`Mean Sq`, q - 2, er$Df, lower.tail = FALSE)))
  last <- x$anova[nrow(x$anova), ]; expect_equal(c(last$Df, last$`Mean Sq`), c(er$Df, er$`Mean Sq`))
  s <- pb_shukla(d, "Yield", "Genotype", "Env", "Block")$table; expect_equal(s$Mean[match(rownames(m), s$Genotype)], unname(rowMeans(m)))
})

few <- rcb[rcb$Genotype %in% paste0("GEN", 1:6) & rcb$Env %in% paste0("E", 1:5), ]   # small, so that the WAASB models are fast
test_that("blocks numbered through all environments give the same results as blocks 1 to r", {
  d <- few; d$Block <- paste(d$Env, d$Block)
  for (f in list(pb_er, pb_ammi, pb_stability_stats, pb_waasb)) {
    x <- f(d, "Yield", "Genotype", "Env", "Block"); y <- f(few, "Yield", "Genotype", "Env", "Block")
    expect_equal(x$table, y$table, tolerance = 1e-6); if (!is.null(y$anova)) expect_equal(x$anova, y$anova, tolerance = 1e-5)
  }
})

test_that("names that metan does not accept are rewritten, with a note", {
  d <- few; d$Env[d$Env == "E1"] <- "2024:wet"; d$Env[d$Env == "E2"] <- "GEN"; d$Genotype[d$Genotype == "GEN1"] <- "a:b"; d$Genotype[d$Genotype == "GEN2"] <- "a-b"
  want <- pb_waasb(few, "Yield", "Genotype", "Env", "Block")$table; x <- pb_waasb(d, "Yield", "Genotype", "Env", "Block")$table
  expect_equal(x$WAASB[x$Genotype == "a-b_1"], want$WAASB[want$Genotype == "GEN1"], tolerance = 1e-6)
  expect_equal(x$WAASB[x$Genotype == "a-b"], want$WAASB[want$Genotype == "GEN2"], tolerance = 1e-6)
  n <- pb_gxe_name_notes(d, "Genotype", "Env"); expect_match(n, "a:b as a-b_1", all = FALSE, fixed = TRUE); expect_match(n, "2024:wet as 2024-wet", all = FALSE, fixed = TRUE)
  expect_null(pb_gxe_name_notes(few, "Genotype", "Env"))
  for (f in list(pb_fw, pb_gge, pb_shukla, pb_ammi)) expect_no_error(f(d, "Yield", "Genotype", "Env", "Block"))
})

test_that("GGE scaled by the SD names an environment without differences", {
  d <- rcb; d$Yield[d$Env == "E3"] <- 0
  expect_error(pb_gge(d, "Yield", "Genotype", "Env", "Block", scaling = "sd"), "same mean in E3", fixed = TRUE)
  expect_equal(sum(pb_gge(d, "Yield", "Genotype", "Env", "Block")$explained[[2]]), 100, tolerance = 1e-3)
})

test_that("a block column called Residual is not taken as the error", {
  d <- rcb[rcb$Env == "E1", ]; x <- pb_sea(d, "Yield", "Genotype", "RCB", "Block")$summary
  names(d)[names(d) == "Block"] <- "Residual"; expect_equal(pb_sea(d, "Yield", "Genotype", "RCB", "Residual")$summary, x)
})
