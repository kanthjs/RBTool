# Example data, the data step of each screen and the variable pickers.

# `pages`: screens the example is offered on; roles preset the variable pickers
examples <- list(
  rcb11 = list(label = "Rice yield: 15 genotypes x 11 sites, RCB (PBTools)", file = "rcb_11sites.csv", pages = c("sea", "met", "gxe"),
               design = "RCB", trait = "Yield", geno = "Genotype", env = "Env", block = "Block", rep = "Block"),
  rcb2 = list(label = "8 genotypes x 2 sites, RCB, two traits (PBTools)", file = "rcb_2sites.csv", pages = c("sea", "met"),
              design = "RCB", trait = c("Y1", "Y2"), geno = "Gen", env = "Site", block = "Blk"),
  rowcol = list(label = "Row-column: 25 genotypes, 2 reps, 2 sites (simulated)", file = "rowcol_2env.csv", pages = character(0), # not offered: RCBD only for now
                design = "RowCol", trait = "Y", geno = "Geno", env = "Env", block = "Row", column = "Col", rep = "Rep"),
  maize = list(label = "Maize: 13 hybrids x 4 environments, 3 reps, 15 traits (metan data_ge2)", file = "maize_ge2.csv", pages = "gxe",
               trait = c("KW", "ED", "CD", "NKR", "PH"), geno = "GEN", env = "ENV", rep = "REP", lower = "PH"))
examples_for <- function(page) { ex <- Filter(function(e) page %in% e$pages, examples); stats::setNames(names(ex), vapply(ex, `[[`, "", "label")) }

file_input <- function(p) fileInput(paste0(p, "_file"), "Data file (.csv, .txt, .xlsx, .xls)", accept = c(".csv", ".txt", ".tsv", ".xlsx", ".xls"))
data_step <- function(p, page, n, selected = NULL) side_step(n, "Data",
  radioButtons(paste0(p, "_src"), NULL, c("Built-in example" = "ex", "Upload file" = "up"), inline = TRUE),
  conditionalPanel(sprintf("input.%s_src == 'ex'", p), selectInput(paste0(p, "_example"), NULL, examples_for(page), selected = selected)),
  conditionalPanel(sprintf("input.%s_src == 'up'", p), file_input(p), layout_help(page)))

# ---- the layout of the file to upload, shown next to the upload box ----
mini_table <- function(head, rows) tags$table(class = "layout-table",
  tags$thead(tags$tr(lapply(head, tags$th))), tags$tbody(lapply(rows, function(r) tags$tr(lapply(r, tags$td)))))
plot_layout <- mini_table(c("Env", "Rep", "Genotype", "Yield", "Height"), list(
  c("E1", "1", "G1", "3285.7", "95"), c("E1", "1", "G2", "3012.4", "101"), c("...", "...", "...", "...", "..."),
  c("E1", "3", "G15", "2870.0", "98"), c("E2", "1", "G1", "4120.5", "."), c("...", "...", "...", "...", "...")))
layout_rules <- function(...) tags$ul(class = "layout-rules",
  tags$li("แถวแรกเป็นชื่อคอลัมน์ ชื่อใดก็ได้ (เลือกคอลัมน์ให้ตรงบทบาทในขั้น Variables)"),
  ..., tags$li("ค่าที่หายไป: เว้นว่าง หรือใส่ NA, . หรือ -"),
  tags$li(".csv, .txt (คั่นด้วยจุลภาค, tab หรือ ;), .xlsx หรือ .xls: อ่านชีตแรกของไฟล์ Excel ชื่อคอลัมน์และข้อมูลเป็นภาษาไทยได้"))
long_rule <- tags$li(strong("หนึ่งแถว = หนึ่งแปลง"), " (รูปแบบยาว): ซ้ำ/บล็อกเป็นแถว ไม่แยกเป็นคอลัมน์ Rep1 | Rep2 | Rep3")
layout_help <- function(page) {
  plots <- tagList(p(class = "mb-1", "ตัวอย่างโครงสร้างข้อมูล (ข้อมูลรายแปลง):"), plot_layout,
    layout_rules(long_rule,
      switch(page,
        sea = tags$li("ต้องมี: พันธุ์, บล็อก (ซ้ำ), ลักษณะที่วัดอย่างน้อย 1 คอลัมน์; คอลัมน์สถานที่ (Env) ใส่เมื่อมีหลายสถานที่ จะวิเคราะห์แยกทีละสถานที่"),
        met = tags$li("ต้องมี: สถานที่ (Env), บล็อก (ซ้ำ) ภายในสถานที่, พันธุ์ และลักษณะที่วัด; แต่ละสถานที่เป็น RCBD"),
        gxe = tagList(tags$li("ต้องมี: สถานที่ (Env), ซ้ำ (Rep), พันธุ์ และลักษณะที่วัด 1 คอลัมน์"),
                      tags$li("MTSI / MGIDI: ลักษณะตั้งแต่ 2 ลักษณะ คอลัมน์ละลักษณะ"),
                      tags$li(strong("ข้อมูลต้องครบ:"), " ทุกพันธุ์ปลูกในทุกสถานที่ และมีซ้ำ (Rep) ทุกสถานที่")))))
  body <- plots
  tags$details(class = "help-box layout-help", open = NA, tags$summary(icon("table"), " โครงสร้างไฟล์ข้อมูล"),
    div(class = "help-body", body, downloadLink(paste0("tpl_", page), tagList(icon("download"), " ดาวน์โหลดไฟล์ตัวอย่าง (.csv) ไปใช้เป็นแม่แบบ"))))
}
# the file a template link downloads
template_file <- c(sea = "rcb_2sites.csv", met = "rcb_11sites.csv", gxe = "rcb_11sites.csv")

# an example file is read the first time it is used, then kept for every screen and session of this R process
example_cache <- new.env()
example_data <- function(k) {
  if (is.null(example_cache[[k]])) example_cache[[k]] <- utils::read.csv(file.path("examples", examples[[k]]$file), check.names = FALSE)
  example_cache[[k]]
}

# reactive data of one screen: list(d = data frame, name, ex = example roles or NULL)
data_server <- function(input, p) reactive({
  if (identical(input[[paste0(p, "_src")]], "up")) {
    f <- input[[paste0(p, "_file")]]; req(f)
    d <- tryCatch(pb_read_table(f$datapath, f$name), error = function(e) NULL)
    validate(need(!is.null(d) && ncol(d) >= 2, "The file could not be read. Save it as .csv, .xlsx or .xls with the column names in the first row."))
    list(d = d, name = f$name, ex = NULL)
  } else {
    k <- input[[paste0(p, "_example")]] %||% names(examples)[1]; e <- examples[[k]]
    list(d = example_data(k), name = e$label, ex = e)
  }
})

guess_col <- function(cols, rx, avoid = character(), default = "") {
  m <- setdiff(cols[grepl(rx, cols, ignore.case = TRUE)], avoid)
  if (length(m)) m[1] else default
}
# numeric columns: at least 80% of the non-missing cells are numbers (missing cells, "", "." and "NA", do not count,
# so a trait with many missing plots stays in the trait list)
numeric_like <- function(d) names(d)[vapply(d, function(v) {
  v <- trimws(as.character(v)); v <- v[!is.na(v) & !v %in% c("", ".", "NA")]
  length(v) > 0 && mean(!is.na(suppressWarnings(as.numeric(v)))) > 0.8
}, NA)]
# numeric columns for the trait list, with names of design columns (block, rep, row, plot, ...) last, so that a
# numbered block column such as "Blk" is not preselected as the trait
design_col_rx <- "block|blk|^rep|^row|^col|^env|site|^loc|trial|season|year|^gen|entry|^line|variet|cultivar|clone|plot|^id$|^no$|^n$|พันธุ์|สถานที่|บล็อก|บล๊อก|^ซ้ำ|^แถว|^แปลง|^ปี|ฤดู|ลำดับ|^ที่$"
# names that tell the role of a column, in English and Thai
role_rx <- c(trait = "yield|^y$|weight|height|ผลผลิต|น้ำหนัก|ความสูง",
             geno = "^gen|genotype|entry|^line|variet|cultivar|clone|hybrid|accession|พันธุ์",
             env = "^env|site|^loc|trial|season|year|สถานที่|สภาพแวดล้อม|จังหวัด|ฤดู|^ปี",
             block = "block|blk|^rep|บล็อก|บล๊อก|^ซ้ำ", rep = "^rep|block|blk|^ซ้ำ|บล็อก|บล๊อก", row = "^row|^แถว", column = "^col|คอลัมน์|สดมภ์")
# The genotype, environment and block columns of a data set guessed from their names, never the same column twice;
# "" when no name fits, so that the user chooses instead of getting the first column.
guess_roles <- function(d, block = "block") {
  cl <- names(d); g <- guess_col(cl, role_rx[["geno"]]); e <- guess_col(cl, role_rx[["env"]], g)
  list(geno = g, env = e, block = guess_col(cl, role_rx[[block]], c(g, e)))
}
trait_cols <- function(d) { num <- numeric_like(d); des <- grepl(design_col_rx, num, ignore.case = TRUE); c(num[!des], num[des]) }

# a select input for one role; `sel` is the column preset from the example or guessed from the names ("" = none fits)
role_select <- function(id, label, cols, sel, optional = FALSE, multiple = FALSE) {
  if (is.null(sel) || !length(sel)) sel <- ""
  ch <- if (optional) c("(none)" = "", cols) else if (identical(sel, "")) c("(เลือกคอลัมน์)" = "", cols) else cols
  selectInput(id, label, ch, selected = sel, multiple = multiple)
}
guess_trait <- function(num) guess_col(num, role_rx[["trait"]], default = if (length(num)) num[1] else "")
