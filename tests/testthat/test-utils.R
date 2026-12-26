# Reading files and the small helpers every analysis goes through.
write_tmp <- function(lines, ext) {
  f <- tempfile(fileext = ext)
  writeLines(enc2utf8(lines), f, useBytes = TRUE)
  f
}

test_that("pb_read_table reads csv and tab files with the same missing-value marks", {
  csv <- pb_read_table(write_tmp(c(" Gen ,Y", "A,1", "B,.", "C,NA", "D,"), ".csv"))
  tsv <- pb_read_table(write_tmp(c("Gen\tY", "A\t1", "B\t.", "C\tNA", "D\t"), ".txt"))
  expect_equal(names(csv), c("Gen", "Y"))
  expect_equal(csv$Y, c(1, NA, NA, NA))
  expect_equal(tsv$Y, csv$Y)
})

test_that("pb_read_table reads the first sheet of a workbook", {
  skip_if_not_installed("writexl")
  f <- tempfile(fileext = ".xlsx")
  writexl::write_xlsx(list(first = data.frame(Gen = c("A", "B"), Y = c("1", ".")), second = data.frame(x = 1)), f)
  d <- pb_read_table(f)
  expect_equal(names(d), c("Gen", "Y"))
  expect_equal(pb_num(d$Y), c(1, NA))
})

test_that("pb_check_cols names missing columns and refuses one column in two roles", {
  d <- data.frame(a = 1, b = 2)
  expect_true(pb_check_cols(d, "a", "b", NULL))
  expect_error(pb_check_cols(d, "a", "zz"), "zz")
  expect_error(pb_check_cols(d, "a", "a"), "two different roles")
})

test_that("harmonic mean of replicates ignores empty levels", {
  expect_equal(pb_harmonic(c(3, 3, 3)), 3)
  expect_equal(pb_harmonic(c(2, 4, 0)), 1 / mean(c(1 / 2, 1 / 4)))
})

test_that("labels are trimmed, so 'G1 ' and 'G1' are one genotype", {
  expect_equal(levels(pb_factor(c("G1 ", "G1", " G2"))), c("G1", "G2"))
})

test_that("pb_stage1 carries the site error variance and replicates to every genotype", {
  rcb <- read.csv(file.path(repo_root, "prototype/app/examples/rcb_11sites.csv"))
  d <- rcb[rcb$Env %in% c("E1", "E2"), ]
  s1 <- pb_stage1(d, "Yield", "Genotype", "RCB", "Block", env = "Env")
  expect_equal(nrow(s1), 30)
  expect_true(all(s1$Reps == 3))
  expect_true(all(tapply(s1$ErrorVariance, s1$Env, function(v) length(unique(v))) == 1))
  expect_error(pb_stage1(d, "Yield", "Genotype", "RCB", "Block", env = ""), "environment column")
})
