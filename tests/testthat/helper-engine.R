# Helper for engine testthat suite (run from repo root: Rscript -e "testthat::test_dir('tests/testthat')")
repo_root <- if (dir.exists("engine/R")) "." else if (dir.exists("../../engine/R")) "../.." else stop("Cannot locate repo root")

for (f in list.files(file.path(repo_root, "engine/R"), pattern = "[.]R$", full.names = TRUE)) {
  source(f)
}

load_design_cases <- function() {
  env <- new.env(parent = globalenv())
  src <- readLines(file.path(repo_root, "scripts/designs_cases.R"))
  eval(parse(text = src[grep("^aug <- rbind", src):(grep("^# ---- dump ----", src) - 1)]), envir = env)
  env
}

load_pinned <- function() {
  p <- file.path(repo_root, "tests/testthat/fixtures/compare_engine_pinned.rds")
  readRDS(p)
}
