# Package supplementary Figure S1 and Tables S1-S3 into supplementary_files/.
library(readr)
library(writexl)
library(here)

out_dir <- here("supplementary_files")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

file.copy(here("figures", "Figure_S1.pdf"), file.path(out_dir, "Figure_S1.pdf"), overwrite = TRUE)
write_xlsx(read_tsv(here("data", "qc_published_genomes", "table-s1.tsv"), show_col_types = FALSE),
           file.path(out_dir, "Table_S1.xlsx"))
file.copy(here("data", "gene_annotation_summary.xlsx"), file.path(out_dir, "Table_S2.xlsx"), overwrite = TRUE)
write_xlsx(read_tsv(here("data", "benchmark_qc", "table-s3.tsv"), show_col_types = FALSE, na = "NA"),
           file.path(out_dir, "Table_S3.xlsx"))
