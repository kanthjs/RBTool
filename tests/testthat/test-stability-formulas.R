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
  # metan tests b = 1 with the pooled error, not with each genotype's own deviation mean square
  expect_equal(abs(t$`t (b1 = 1)`), unname(abs(b - 1) / sqrt(err$`Mean Sq` / r / sum(I^2))), tolerance = 1e-6)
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
