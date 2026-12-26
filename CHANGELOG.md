# Changelog

All notable changes to RBTool. Dates are when the change was made; versions follow the app version written by
`scripts/build_app.R` (`0.9.<CI run number>` on GitHub Pages from 0.9.0; `0.1.<CI run number>` before).

## 0.9.0 - 2026-11-09

First version for general use.

### Changed (2026-12-26)
- Finlay-Wilkinson and Eberhart-Russell: a slope is now tested against 1 with the deviations of the genotype from its own line (environments - 2 df). metan uses the plot error alone, and with a GxE variance as large as the error variance it called 30% of the slopes different from 1 when all were 1 (simulation), instead of 5%. Fewer slopes may now differ from 1. The slopes are unchanged; metan's p-value stays in the column "p (pooled error)".
- Tukey and Dunnett after a mixed model: the intervals now use the error degrees of freedom (Satterthwaite; those of the ANOVA when the data are balanced) instead of the normal distribution, as PBTools. With 2 or 3 replicates the old intervals found a difference between equal genotypes in 10 to 20% of simulated trials instead of 5%. Fewer pairs may now be significant. The means and SE are unchanged; the PBTools intervals stay as an option, with a warning. The 95% confidence intervals in the plots of the means use these degrees of freedom too.
- Likelihood ratio tests of variances (genotype, environment, GxE; also WAASB): the p-value is now half that of the chi-square test, because a variance cannot be negative; the old test was too strict. More variances may now be significant. The p-value of PBTools stays in its own column, "P (chi-square)" ("Pr(>Chisq)" for WAASB).
- Shukla, PBTools model: Lower and Upper are now the 95% interval of each genotype's own SD, computed in closed form. The intervals of PBTools were much too wide for all genotypes but the first (GEN10: 192 to 2,515 instead of 424 to 1,137), and nlme computed them with an error that differed between computers. The estimates are unchanged.
- Annicchiarico index: z = 0.674 (75% confidence), the default of metan, instead of 1.645. Its values and ranks change.
- Two-stage: new weights 1/(GxE variance + variance of the stage-1 mean), now the default of the app. The weights 1/SE² of PBTools leave out the GxE variance, so one or two precise sites could decide the ranking of the genotypes; they stay as an option, with a warning. The advice after a significant Bartlett test points to the new weights. The stage-1 table has a new column, VarMean.
- One-stage, genotype random: the heritability was too high, because the error variance was divided by the number of environments twice, as in PBTools. It now follows the formula shown in the app, s2g / (s2g + s2ge/e + s2e/(r e)), and agrees with metan; it no longer agrees with PBTools. BLUPs, variances and tests do not change. The two-stage analysis was not affected.
- "Reps per genotype" in the multi-environment summary is now called "Plots per genotype": it counts the plots of all environments.
- Word report, one-stage and two-stage: the heritability formula now has the GxE variance, and the report says not to use the heritability of the two-stage analysis weighted by 1/SE².
- AMMI: the PCs are tested with the F_R test (Cornelius 1993; Piepho 1995) instead of Gollob's F, which called PC1 significant in 19-66% of simulated data sets without any GxE. Fewer PCs may now be significant. The ANOVA table has the degrees of freedom of the test. Percentages, scores and ASV are unchanged.
- GGE biplot, Thai reading: it now gives the F test of GxE and speaks of crossover only when GxE is significant, as something to check; the environments that are alike or opposite are found from the real correlations of the genotype means, not from the angles.
- Word report: it now has the warnings of the screen (data check, missing values, weights 1/SE²), the Thai summary and the notes on the tables, and lists only the settings that the chosen method uses.

### Fixed (2026-12-26)
- GGE biplot of a trait with small values (e.g. harvest index): the percentages explained were wrong and could add up to more than 100 (92% and 30% instead of 63% and 20%), because metan rounds the total to 2 decimals. AMMI had a smaller error of the same kind (sums of squares and ranks of ASV).
- AMMI and Eberhart-Russell with missing plots: the tests of the PCs and of s2di counted the plots as if none were missing. With a quarter to half of the plots of some replicates missing, PC1 was significant in 19-37% of simulated data sets without GxE; now about 5%.
- Stability statistics when the blocks are numbered through all sites (1 to 33 for 3 blocks at 11 sites): metan counted 33 replicates, and the ecovalence, s2di and the tests of AMMI and Eberhart-Russell were wrong (the ecovalence 11 times too large).
- Shukla with missing plots: the means and their ranks were those of the plots; they are now the means over the environments, as in the other methods.
- GxE methods stopped with a message of metan when a name had ":" (e.g. 2024:wet) or an environment was called GEN; such names are now written differently, with a note.
- GGE scaled by the standard deviation: a plain message when all genotypes have the same mean in an environment.
- Mixed models: a block column called "Residual" was taken as the error variance too, and the tables had double rows.
- A site where every plot has the same value (e.g. a disease score of 0 everywhere) stopped the single-environment and two-stage analyses of all sites ("not a positive definite matrix"), and LSD. That site is now left out, with a note.
- Two-stage: the tables, plots, Excel file and Word report called the trait "Mean"; they now give its name. The Thai summaries of one-stage and two-stage name the trait too.
- Combined ANOVA with environments fixed and a genotype missing in an environment: the LSD was empty and Tukey stopped. The genotype means are now adjusted with the additive model and tested with the pooled error, and a note names the empty cells (also with environments random).
- LSD and DMRT compare plain means (agricolae). When plots are missing and these differ from the adjusted means of the analysis, a note now says so and for which genotypes.
- WAASB when the GxE variance is estimated as 0: the genotypes were still ranked 1, 2, 3, ... for stability. WAASB is now 0 for all without ranks, WAASBY uses the mean alone, and the screen and the report say so. MTSI names the traits for which it uses the mean alone.
- MTSI / MGIDI: when a trait has no values in an environment, that environment is left out for all traits; the note now says so, and also names genotypes and counts plots left out.
- Thai summaries with several traits: the GxE test, the best genotype and the SED are given for each trait. Before, the GxE test of the first trait stood for all and the highest mean was sought across traits.
- Thai readings of AMMI and GGE say "high mean" instead of "high yield" and that high values are taken as good, so that traits where low is good are not misread.
- GxE screen, heatmap: it shows the data and variables of the run, not those chosen afterwards.
- SVG and PDF downloads with a larger or smaller "Text and point size" had the wrong size (20 cm became 12.5 cm at 1.6).
- LSD and DMRT stopped on the web site ("there is no package called 'AlgDesign'") after agricolae 1.3-8 came to CRAN: the site has agricolae 1.3-7, which needs AlgDesign. The export of the site now stops when a package that another one needs is missing.
- Word report: the Method paragraph always said that means were compared with Tukey or Dunnett from multcomp. It now names the comparison that was made (Tukey, Dunnett and its control, LSD or DMRT), the alpha and the package used (emmeans by default), or says that there was none; the likelihood ratio test is mentioned only when it was made.
- After a run that failed, the Excel download still had the mean comparisons of the run before.
- Methods page, guide and CITATION.cff: removed an F test of Shukla's variance, ggsave() and `method =` arguments that do not exist, said that the Cullis heritability is not computed, and added agricolae.
- AMMI: the Total row counted the interaction twice (e.g. 634 instead of 494 degrees of freedom).
- Stability statistics stopped with "'x' and 'w' must have the same length" when fewer than two AMMI terms were significant; AMMI then left out the ASV table without a message.
- About once in 900 starts of the app, Methods (or another tab) opened a blank page, because two sets of tabs had the same random number.
- The note on missing values of one-stage and two-stage analyses showed the number of environments as an environment name ("Yield in 3").
- Stability statistics: ASV and WAASB (and the rank of ASV) were given to the wrong genotypes when the names mix upper and lower case (e.g. RD6, kdml105), because metan::ge_stats joins tables sorted in two orders.
- Files (.csv, .txt): genotype codes are kept as typed. Before, 001 became 1, 1E2 became 100, T became TRUE, and 1.1 and 1.10 became one genotype.
- A corrected file uploaded under the same name: the old results were not marked as out of date.
- Compare means after a change of the Genotype picker compared the levels of the new column; it now uses the column of the last run.
- Tukey letters: "a" is now the group with the highest mean, as for LSD and DMRT, and the table is sorted by mean and shows the means. Before, the letters followed the order of the names, so "a" could be the lowest mean. The groups themselves are the same.
- MTSI / MGIDI: genotypes called T1, T2, ... were shown with trait names in the MGIDI contributions.

### Added (2026-12-26)
- Mixed models with genotype fixed (single environment, one-stage, two-stage): an F test of the genotypes. One-stage had only a chi-square test, which finds differences too often with few environments, and the others had none.
- Heritability of Cullis et al. (2006) beside the usual one (single environment and one-stage, genotype random), for trials with missing plots.
- Loading screen: when the browser blocks service workers (some private modes and in-app browsers), it now says so instead of loading without end.
- GitHub runs the engine tests (`tests/testthat`) before every deploy, at the same time as the app tests; the site is not updated when one fails. Pull requests run the same tests.

### Added (2026-12-22)
- Data check under the variable pickers of every screen, before Run, and again above the results when it finds something: cells that are not numbers (with their row), the same genotype twice in a block, names that differ only in case or spaces, rows without a genotype / environment / block, and missing genotype x environment cells. It only reports; the data are not changed.
- Files: Thai CSV files saved by Excel (code page 874) and "Unicode text" (UTF-16) are read; the separator (comma, tab or semicolon) is detected in .csv and .txt; "3,285.7" and, in semicolon files, "5,2" are numbers; "-", "N/A" and Excel error cells are missing values; blank rows and unnamed empty columns are dropped; repeated column names are made unique.
- Thai column names (พันธุ์, สถานที่, ซ้ำ, บล็อก, ผลผลิต, ...) are recognised for the variable pickers.
- `prototype/tests/test_server.R` takes the parts to run (`screens`, `gxe`, `plots`, `data`), so that they can run at the same time.

### Fixed (2026-12-22)
- Tukey and Dunnett: genotype names with "-" or "/" (e.g. "IR64-Sub1") came out blank or cut in the pairs, and names with " - " could give wrong or missing letters. The pairs are now taken from the contrast coefficients, not from their labels.
- Shukla, PBTools model: genotype names with a "." stopped the model.
- Variables: a column "Block" was preselected as the environment too ("loc"); a role whose column cannot be guessed is now left to choose instead of taking the first column.
- Plots of data with Thai names: Thai text was drawn as empty boxes in the browser and as dots in PDF downloads. These plots now use the Chulabhorn font bundled with the app; their PDF holds a 300 dpi picture, because pdf() cannot use a font file. Plots without Thai text are unchanged.
- A trait without values in one environment stopped the analysis of all of them; that environment is now left out with a note.
- Plain messages for a wrong block column (no error degrees of freedom), for Run without variables (names the missing ones) and for incomplete GxE data (names the missing cells).

### Changed (2026-11-28)
- Data with more than 20% missing values (per trait and environment; per trait in one-stage and two-stage), which PBTools does not analyse: the analysis still runs and a warning above the results says which trait and environment and how many rows are missing.
- GGE biplot: the default singular value partitioning is symmetrical, as PBTools; it was environment-focused.

### Fixed (2026-11-28)
- Two-stage, genotype random, no weight: a negative GxE variance (residual smaller than the pooled error variance) is set to 0 before the heritability, as PBTools does; before, the heritability could be below 0 or above 1.
- Engine regression tests in `tests/testthat/` (`Rscript -e "testthat::test_dir('tests/testthat')"`).
- Plain error messages instead of the lme4 / lm ones: a block or replicate column with one level (no replication) names the column and the environment, in every analysis; two-stage with one environment asks for two; the combined ANOVA names an environment with too few observations.
- DMRT with unequal replication: the critical range showed "Inf to -Inf" with R warnings; it now says it differs between pairs, as LSD does.
- Variables: a numbered design column (e.g. "Blk", "Gen") is no longer preselected as the trait; columns named like block, replicate, row, plot, genotype or site come last in the trait list.
- Variables: a trait with more than 20% missing cells was left out of the trait list (missing cells counted as text); only filled cells count now.
- Excel downloads: sheet names longer than 31 characters (GxE) are shortened without the R warning.

### Added (2026-11-08 to 2026-11-09)
- A "what you get" box under the choices of step 1 on every screen: when to use the analysis, what it gives, what it does not, and the question it answers. Single and Multi-environment: one box each for ANOVA, genotype fixed and genotype random; GxE & stability: one box for each of the eight analyses.
- Feedback: "ส่งข้อเสนอแนะ" in the navbar and buttons on the About page open the Google Form, with a diagnostic report to copy (app version, R, settings of the active screen, last error; no data values). `scripts/create_feedback_form.gs` builds the form.
- Mean comparison shows one trait | environment at a time, with an "All" option, so that letters of different environments are not read together.
- Two-stage with weights 1/SE² and genotype random: a warning that its heritability depends on the units of the data (the GxE variance is fixed at 1, as PBTools); the Thai summary leaves it out.

### Changed (2026-11-08 to 2026-11-09)
- Step 1 is "Analysis" on every screen; on Single and Multi-environment the genotype effect (fixed or random) moved into it, next to the method.
- Multi-environment: the method is Combined ANOVA or Mixed model. One-stage (default) or two-stage, and the weights of the site means (default now 1/SE²), are under "How the sites are combined".
- Data tab lists every row (scroll box, header kept in view) with the number of empty cells, instead of the first 10 rows.
- Methods: descriptive statistics cite R (mean(), sd()); the list of differences from PBTools is removed.

### Removed (2026-11-08 to 2026-11-09)
- Two-stage from a file of site means (and the stage-1 means example and template): two-stage now always computes stage 1 from the plot data.
- The key-number cards above the results.

### Fixed (2026-11-08 to 2026-11-09)
- The app did not start: an invalid escape (`\(`) in a Methods text.
- Two-stage with genotype fixed: the results page failed ("argument is of length zero").

### Added (2026-11-07)
- Loading screen as in RDstat (`prototype/loading_screen.html`, put into the site by the new `scripts/export_site.R`): RBTool name and colours, progress bar estimated from the last load in the browser, seconds elapsed and left, the three loading steps, a note that the data stay in the browser, and a hint when it takes over 3 minutes. CI exports with this script and installs `png`, which the server tests need (deploy run #6 stopped there).
- GGE biplot: all ten metan views (basic, mean vs. stability, which-won-where, discriminativeness vs. representativeness, examine an environment, ranking environments, examine a genotype, ranking genotypes, compare two genotypes, relationship among environments), chosen on the Plot tab with pickers for the environment / genotypes, label and point size, and a help box on reading each view. AMMI: nominal yield vs. environment PC1 added.
- Live View plots (as RDstat) on every Plot tab: the plot is drawn at the proportions of the file that will be downloaded; size presets (standard, square, journal 1 and 2 columns, slide, custom cm with a text-size slider) and PNG / SVG / PDF download.
- Thai reading of the AMMI (ANOVA shares, AMMI1, AMMI2, ASV and ssiASV from metan::ammi_indexes) and GGE results (which-won-where mega-environments, mean vs. stability, ideal genotype and environment, environment correlations); also in the Word report. AMMI stability indexes table.
- More metan plots in GxE: AMMI scree plot (from metan's AMMI table) and residuals (metan::residual_plots); WAASB genotype BLUPs (metan::plot_blup), eigenvalues (metan::plot_eigen) and mixed-model residuals; correlations among the traits (metan::corr_plot) and a Venn of the MTSI and MGIDI selections (metan::venn_plot). The metan plots are drawn with one RBTool theme (theme_rbtool, through metan's plot_theme argument), Okabe-Ito colours (genotypes blue, environments vermillion) and readable legends; the theme, font and black-and-white options also reach patchwork and GGally plots; GGally matrices and recorded base plots download like ggplots.
- Plot options under every plot: theme (as designed, classic, framed with light grid, minimal), font size and black and white (greyscale) for print, applied to the Live View and the downloaded file; plot options and download size no longer mark the results as changed. New plots: WAASBY ranks over weighting scenarios (metan::wsmp) and variance components as shares of the total (mixed models, Single and Multi-environment).
- Publication plots: genotype means as points with error bars (SE or 95% CI; t for ANOVA, z for mixed models) and the letter groups of the last Tukey / LSD / DMRT run (Single and Multi-environment; the bar chart stays as an option); genotype x environment heatmap ordered by genotype and environment means, colour-blind-safe viridis scale (Multi-environment and the stability methods of GxE); mean vs. slope b four-part plot for Finlay-Wilkinson and Eberhart-Russell (size = s2di, colour = stable), labels kept apart with ggrepel.
- Mean comparisons: LSD (Fisher) and DMRT (Duncan) from agricolae (LSD.test, duncan.test) with the Standard ANOVA and Combined ANOVA methods (Combined ANOVA with environments random: GxE mean square as error); agricolae added to the bundle (one extra dependency, AlgDesign).
- GxE: WAASB / WAASBY (metan::waasb) with a live weight slider for mean vs. stability and selection intensity, WAASBY ranking, four-quadrant plot and BLUP biplot; multi-trait selection with MTSI (metan::mtsi) and MGIDI (metan::mgidi, on BLUPs or means) with per-trait direction (lower is better), selection intensity, selection differentials and strengths / weaknesses; Thai readings. Traits without genetic variance are left out of MGIDI on BLUPs with a note. New example: maize, 13 hybrids x 4 environments, 15 traits (metan data_ge2).
- Multi-environment: "Combined ANOVA" method (Gomez & Gomez 1984): Env + Rep(Env) + Genotype + GxE with stats::lm; environments random (Env tested against Rep(Env), genotype against GxE, as aov with Error strata) or fixed (pooled error); CV, LSD, Bartlett's test and the error mean square of each site; Tukey / Dunnett with the error term of the genotype F test.
- Single environment: "Standard ANOVA" method (RCBD, blocks and genotypes fixed, stats::lm / anova) with the ANOVA table, CV and LSD; Tukey / Dunnett comparisons work on it.
- CI (`.github/workflows/pages.yml`) installs agricolae so that Shinylive bundles it. The Pages deploy step waits up to 30 minutes (deploy run #4 timed out at the default 10). Bundle measured: see docs/PACKAGES.md.
- Data layout guide with an example table and a template download next to every upload box; .xls named in the upload labels (it was already read); "." and "NA" cells in Excel files are missing values, as in CSV files.

### Changed (2026-11-07)
- Methods page rewritten in the RDstat style: R package table (version, use, functions) with software references; topics in accordions grouped by analysis, each with its Thai description, software, functions, its own references and a copy button; full list of method references.
- Single environment lists Standard ANOVA first and Multi-environment lists Combined ANOVA first (the defaults).
- GxE & stability: the methods are listed under three headings, "Stability", "Multivariate biplots" and "Modern BLUP & multi-trait selection" (a separate Selection menu was tried and dropped as more confusing).
- Every screen starts with the Method step (Single environment: Method, Experimental design, Data, Variables, Genotype effect, as on Multi-environment); the GxE step "Analysis" is now "Method".
- Multi-environment screen: RCBD only; the row-column example is no longer offered.
- Pressing Run before the variable lists have loaded gives a clear message.

### Fixed (2026-11-07)
- Tukey letters failed when genotype codes are numbers (emmeans writes "Gen2 - Gen1"); the factor name is now taken off.

### Changed
- Finlay-Wilkinson now shows the slope, its t test and R2 only; the deviation from regression and the joint-regression ANOVA moved to the new Eberhart-Russell choice.
- `scripts/pkg_compare_gxe.R`: GGE line works with statgenGxE 1.0.11; new check of metan::Shukla against agricolae::stability.par on the same data (identical ranks, agricolae = metan x reps). Rerun 2026-11-06 with lme4 2.0.6: `compare_engine.R` 97/97.
- The project is named RBTool everywhere (app title, README, guide); the source link on the Info page pointed to github.com/kanthjs/PBTool-Rev and now points to github.com/kanthjs/RBTool.
- Single-environment screen: RCBD only (the engine keeps all seven PBTools designs, and they are still checked against PBTools).
- Mean comparisons are about 100 times faster: Tukey and Dunnett intervals now come from emmeans (Tukey-Kramer, Dunnett) and the letter groups from multcompView. Tukey for 11 sites took 5 minutes, now under 2 seconds. The exact multcomp intervals that PBTools uses are still available with the option "Exact intervals as in PBTools"; the default intervals agree with them within about 1% (identical for balanced data).
- Row-column example (multi-environment) replaced by a valid layout: 25 genotypes, 5 x 5, two replicates built from two orthogonal latin squares, two sites.

### Removed
- Alpha-lattice, augmented RCB, augmented latin square and latinized row-column examples: the simulated layouts were not valid designs (some genotypes appeared twice in a replicate). `scripts/check_examples.R` now checks every example layout.

### Added
- Eberhart-Russell regression (`pb_er`, metan::ge_reg) as its own choice on the GxE screen: slope b1 with its t test, deviation from regression s2di with its F test, R2, the joint-regression ANOVA, and a class for each genotype (response to environments, predictable, stable when b1 = 1 and s2di = 0 at alpha 0.05); plot of b1 against s2di; Thai summary, Excel and Word. Checked against PBTools: same slope, and s2di + pooled error / reps equals the PBTools MSDev (`compare_engine.R`, now 99 points).
- `CITATION.cff` (RBTool and the R packages it uses) and a "วิธีอ้างอิง" (How to cite) section on the Info page: the citation of RBTool with its version, and the package to cite for each analysis, with DOIs.
- Descriptive statistics (`pb_descriptive`), as PBTools `DescriptiveStatistics` with the statistics its dialogs use (number of non-missing observations, mean, SD): by environment on the single-environment screen, over all plots for one-stage, over the stage-1 means for two-stage. Shown as a result card and in the Excel and Word downloads; identical to PBTools (`scripts/compare_engine.R`).
- `scripts/check_examples.R` (example layouts), `scripts/timing.R` (time of each analysis).
- multcompView declared for Shinylive and the deploy workflow.

## 0.1.0 - 2026-11-03

### Added
- Engine on published packages (`engine/R`): single environment (`pb_sea`, lme4 + emmeans, seven PBTools designs), stage-1 table (`pb_stage1`), one-stage and two-stage multi-environment analyses (`pb_one_stage`, `pb_two_stage`), Tukey and Dunnett comparisons (`pb_pairwise`, multcomp), Finlay-Wilkinson (`pb_fw`, metan), Shukla (`pb_shukla`, metan; PBTools form with nlme), stability statistics (`pb_stability_stats`, metan), AMMI (`pb_ammi`, metan), GGE biplot (`pb_gge`, metan), PBTools residual plots (`pb_diag_plot`).
- Shiny app (`prototype/app`) with the RDstat layout: Home, Single environment, Multi-environment, GxE & stability, Methods, About; Thai summaries, Excel and Word downloads, residual checks, stale-result marking; headless tests (`prototype/tests/test_server.R`).
- Reference material: recovered PBTools 1.1 R functions, decompiled Java bridge, outputs of the original on R 2.15.1, and the port to R 4.5 (`reference/pbtools-port`) used as the yardstick; `scripts/check_port.sh` (port vs original, 33 cases) and `scripts/compare_engine.R` (engine vs port).
- GitHub Pages workflow for the Shinylive export.
- Red theme (#A61C1C), so the app is not mistaken for RDstat.
