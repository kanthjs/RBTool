# Genotype names and files as users have them
rcb <- read.csv(file.path(repo_root, "reference/data/RCB_ME.csv"))
rcb <- rcb[rcb$Env %in% c("E1", "E2"), ]
lv <- unique(rcb$Genotype)
rename <- function(n) { d <- rcb; d$Genotype <- n[match(rcb$Genotype, lv)]; d }
pairs_of <- function(d, type, method) {
  m <- pb_sea_anova(d[d$Env == "E2", ], "Yield", "Genotype", "Block")$models
  pb_pairwise(m, "Genotype", type, control = d$Genotype[1], all = TRUE, method = method)
}

test_that("comparisons name the right pair whatever the genotype names look like", {
  nms <- list(sprintf("IR-%02d-Sub1", 1:15), sprintf("RD 6 - %02d", 1:15), sprintf("A/%02d", 1:15), as.character(101:115), sprintf("A (%02d)", 1:15))
  for (n in nms) for (type in c("Tukey", "Dunnett")) for (method in c("emmeans", if (type == "Dunnett") "multcomp")) {
    d <- rename(n); e2 <- d[d$Env == "E2", ]; mn <- tapply(e2$Yield, e2$Genotype, mean)
    x <- pairs_of(d, type, method)
    expect_equal(as.numeric(mn[x$table$`Genotype i`] - mn[x$table$`Genotype j`]), x$table$Difference, tolerance = 1e-6)
    if (type == "Tukey") expect_setequal(x$letters$Genotype, n)
  }
})

test_that("exact Tukey intervals name the right pair", {
  d <- rename(sprintf("RD 6 - %02d", 1:15)); d <- d[d$Genotype %in% sprintf("RD 6 - %02d", 1:5), ]
  e2 <- d[d$Env == "E2", ]; mn <- tapply(e2$Yield, e2$Genotype, mean); x <- pairs_of(d, "Tukey", "multcomp")
  expect_equal(nrow(x$table), 10)
  expect_equal(as.numeric(mn[x$table$`Genotype i`] - mn[x$table$`Genotype j`]), x$table$Difference, tolerance = 1e-6)
})

test_that("the PBTools Shukla model keeps genotype names with a dot", {
  set.seed(1)
  d <- expand.grid(GEN = factor(sprintf("A.%02d", 1:6)), ENV = factor(1:8)); d$Y <- rnorm(48, 10 + as.integer(d$GEN))
  s <- pb_shukla_gls(d)
  expect_equal(s$Genotype, levels(d$GEN)); expect_false(anyNA(s$Estimate))
})

read_bytes <- function(b, ext = ".csv") { f <- tempfile(fileext = ext); writeBin(b, f); pb_read_table(f) }
read_text <- function(x, ext = ".csv") read_bytes(charToRaw(enc2utf8(x)), ext)
thai <- "สถานที่,ซ้ำ,พันธุ์,ผลผลิต\r\nเชียงใหม่,1,กข6,500\r\nเชียงใหม่,2,กข15,510\r\n"

test_that("Thai files are read in UTF-8, code page 874 and UTF-16", {
  want <- read_text(thai)
  expect_equal(names(want), c("สถานที่", "ซ้ำ", "พันธุ์", "ผลผลิต")); expect_equal(want[[3]], c("กข6", "กข15"))
  expect_equal(read_bytes(c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw(enc2utf8(thai)))), want)
  expect_equal(read_bytes(iconv(thai, "UTF-8", "CP874", toRaw = TRUE)[[1]]), want)
  expect_equal(read_bytes(c(as.raw(c(0xff, 0xfe)), iconv(gsub(",", "\t", thai), "UTF-8", "UTF-16LE", toRaw = TRUE)[[1]]), ".txt"), want)
})

test_that("separators, number formats and blank cells", {
  want <- data.frame(Gen = c("G1", "G2"), Y = c(5.2, 5.4))
  expect_equal(read_text("Gen;Y\nG1;5,2\nG2;5,4\n"), want)
  expect_equal(read_text("Gen,Y\nG1,5.2\nG2,5.4\n", ".txt"), want)
  expect_equal(read_text("Gen,Y,,\nG1,5.2,,\n,,,\nG2,5.4,,\n,,,\n") |> `rownames<-`(NULL), want)
  expect_equal(read_text("Gen,Y\nG1,\"3,285.7\"\nG2,-\nG3,310\n")$Y, c(3285.7, NA, 310))
  expect_equal(names(read_text("Gen,Y,Y\nG1,1,2\n")), c("Gen", "Y", "Y_1"))
  # text that only looks like a number with commas stays text in a column of names
  expect_type(read_text("Gen,Y\n\"1,234\",1\nG2,2\nG3,3\n")$Gen, "character")
  # a cell that is not a number is kept as typed, so that the data check can show it
  expect_equal(read_text(paste0("Y\n", paste(c("12*", 1:9), collapse = "\n"), "\n"))$Y[1], "12*")
})

test_that("a trait not measured in one environment does not stop the others", {
  d <- rcb; d$Yield[d$Env == "E1"] <- NA
  for (r in list(pb_sea_anova(d, "Yield", "Genotype", "Block", env = "Env"), pb_sea(d, "Yield", "Genotype", "RCB", "Block", env = "Env"))) {
    expect_equal(r$summary$Environment, "E2"); expect_match(r$missing, "no values in E1", all = FALSE)
  }
  expect_match(attr(pb_stage1(d, "Yield", "Genotype", "RCB", "Block", env = "Env"), "missing"), "no values in E1", all = FALSE)
  d$Yield <- NA; expect_error(pb_sea_anova(d, "Yield", "Genotype", "Block", env = "Env"), "Yield has no numbers", fixed = TRUE)
})

test_that("a wrong block column gives a plain message", {
  d <- rcb; d$Plot <- seq_len(nrow(d))
  expect_error(pb_sea_anova(d, "Yield", "Genotype", "Plot", env = "Env"), "Check that Plot is the block", fixed = TRUE)
  expect_error(pb_sea(d, "Yield", "Genotype", "RCB", "Plot", env = "Env"), "Check that Plot is the block", fixed = TRUE)
  expect_error(pb_one_stage(d, "Yield", "Genotype", "Env", "RCB", "Plot"), "Check that Plot is the block", fixed = TRUE)
  expect_error(pb_combined_anova(d, "Yield", "Genotype", "Env", "Plot"), "Check that Plot is the block", fixed = TRUE)
})

test_that("a separator at the end of the data rows does not shift the columns", {
  d <- read_text("Env,Gen,Y\nE1,G1,5.2,\nE1,G2,5.4,\n")
  expect_equal(names(d), c("Env", "Gen", "Y")); expect_equal(d$Y, c(5.2, 5.4)); expect_equal(d$Env, c("E1", "E1"))
})

test_that("row names give the row of the file", {
  expect_equal(rownames(read_text("sep=;\nGen;Y\nG1;1\n\nG2;2\n")), c("2", "4"))
})

test_that("one-stage keeps a site without replication when another one is replicated", {
  d <- rcb; e1 <- which(d$Env == "E1"); keep <- e1[d$Block[e1] == ifelse(match(d$Genotype[e1], lv) <= 8, 1, 2)]
  d <- d[c(keep, which(d$Env == "E2")), ]
  r <- pb_one_stage(d, "Yield", "Genotype", "Env", "RCB", "Block")
  expect_equal(r$info$`N used`, 60); expect_equal(nrow(r$geno), 15)
  expect_error(pb_combined_anova(d, "Yield", "Genotype", "Env", "Block"), "in environment E1", fixed = TRUE)
})

test_that("genotype codes in a csv file are kept as typed", {
  f <- tempfile(fileext = ".csv")
  writeLines(c("Gen,Y", "001,1", "01,2", "1.1,3", "1.10,4"), f)
  expect_equal(as.character(pb_read_table(f)$Gen), c("001", "01", "1.1", "1.10"))
  rd <- function(...) { writeLines(c("Gen,Y", ...), f); pb_read_table(f) }
  expect_equal(rd("1E2,1", "100,2")$Gen, c("1E2", "100"))
  expect_equal(rd("T,1", "F,2")$Gen, c("T", "F"))                       # not TRUE / FALSE
  expect_equal(as.character(rd("3000000000,1", "100000,2")$Gen), c("3000000000", "100000"))
  # plain numbers are still numbers, and a trait typed with fixed decimals gives the same analysis as text
  d <- rd("1,5.2", "2,5.25"); expect_type(d$Gen, "integer"); expect_type(d$Y, "double")
  txt <- rcb; txt$Yield <- sprintf("%.3f", txt$Yield); num <- txt; num$Yield <- as.numeric(num$Yield)
  expect_equal(pb_sea_anova(txt, "Yield", "Genotype", "Block", env = "Env")$anova, pb_sea_anova(num, "Yield", "Genotype", "Block", env = "Env")$anova)
})
