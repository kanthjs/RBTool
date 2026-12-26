# Export the app as a static Shinylive site, with RBTool's loading screen (prototype/loading_screen.html, taken from
# RDstat) in place of Shinylive's bare animation while R downloads and the app starts.
# Usage (from the repo root, after scripts/build_app.R): Rscript scripts/export_site.R [destdir]   (default: _site)
args <- commandArgs(trailingOnly = TRUE)
dest <- if (length(args)) args[1] else "_site"
loading <- paste(readLines(file.path("prototype", "loading_screen.html"), encoding = "UTF-8"), collapse = "
")
shinylive::export(
  "prototype/app", dest,
  template_params = list(title = "RBTool", include_before_body = loading)
)
# The loading screen is drawn in the app's font, Chulabhorn Likit, before the app (which bundles it in app.json) runs,
# so the two font files are also copied to <destdir>/fonts
dir.create(file.path(dest, "fonts"), showWarnings = FALSE)
fonts <- file.path("prototype", "app", "www", "fonts", c("ChulabhornLikitText-Regular.ttf", "ChulabhornLikitText-Bold.ttf"))
stopifnot(all(file.copy(fonts, file.path(dest, "fonts"), overwrite = TRUE)))

# Every package that a bundled package imports must be in the site too. Shinylive follows the imports of the versions
# installed here, but bundles the versions built for the browser, which can be older and import others: LSD and DMRT
# stopped on the site ("there is no package called 'AlgDesign'") when agricolae 1.3-8 came to CRAN.
webr <- file.path(dest, "shinylive", "webr")
tgz <- list.files(file.path(webr, "packages"), pattern = "[.]tgz$", recursive = TRUE, full.names = TRUE)
have <- sub("_.*", "", basename(tgz))
# packages that Shinylive always has: its own library image (shiny, bslib, ...) and those that come with R
image <- jsonlite::fromJSON(file.path(webr, "library.js.metadata"))$files$filename
always <- c(sub("^/?([^/]+)/DESCRIPTION$", "\\1", grep("^/?[^/]+/DESCRIPTION$", image, value = TRUE)), rownames(installed.packages(priority = "base")))
imports <- function(f) {
  d <- tempfile(); on.exit(unlink(d, recursive = TRUE))
  desc <- file.path(sub("_.*", "", basename(f)), "DESCRIPTION")
  utils::untar(f, files = desc, exdir = d)
  x <- read.dcf(file.path(d, desc), fields = c("Depends", "Imports"))
  setdiff(trimws(sub("[(].*", "", unlist(strsplit(x[!is.na(x)], ",")))), c("R", ""))
}
need <- lapply(stats::setNames(tgz, have), imports)
gone <- lapply(need, setdiff, c(have, always)); gone <- gone[lengths(gone) > 0]
if (!length(tgz) || length(always) < 20) stop("the packages of the site could not be read")
if (length(gone)) stop("packages missing from the site: ", paste(sprintf("%s (needed by %s)", vapply(gone, paste, "", collapse = ", "), names(gone)), collapse = "; "),
                       ". Name them in the if (FALSE) block of prototype/app/app.R and install them in pages.yml.")
cat(length(tgz), "packages in the site, none missing\n")
