# Build data/gene_annotation_summary.xlsx, data/secretome_counts.tsv, data/repeatmasker_summary.tsv,
# and data/rnaseq_mapping_rates.tsv from Helixer, functional annotation, RNA-seq, and secretome outputs.
library(tidyverse)
library(Biostrings)
library(rtracklayer)
library(here)
library(writexl)

project_root <- Sys.getenv("PROJECT_DATA", file.path("/share/callahanlabbio", Sys.getenv("USER"), "downy"))
hardmask_dir <- file.path(project_root, "results/repeatmask-gene-prediction/focal/hardmasked")
helixer_dir <- file.path(project_root, "results/repeatmask-gene-prediction/focal/helixer")
rnaseq_dir <- file.path(project_root, "results/rnaseq-support")
secretome_dir <- file.path(project_root, "results/secretome-effectome")

isolates <- tribble(
  ~sheet,    ~assembly,                           ~rnaseq,
  "MSU1",    "Pseudoperonospora_cubensis_MSU1",   "Pcub_MSU1",
  "SC1982",  "Pseudoperonospora_cubensis_SC1982", "Pcub_SC1982",
  "OR502AA", "Pseudoperonospora_humuli_OR502AA",  "Phum_OR502AA"
)
counted_assemblies <- c(isolates$assembly, "Peronospora_effusa_UA202013_star")
not_tested <- "not tested"
# Proteins excluded from the final soluble secretome, with the workbook's curation_note.
# Their raw tool predictions stay in the sheet.
curation_notes <- c(
  "Pcub-MSU1_003_000782.1" = paste(
    "Excluded from curated secretome: suspected gene-model artifact (25,712 aa; anomalous microexons and",
    "splice boundaries; limited RNA splice support; best DIAMOND hit covers only 14.5% of query).",
    "Raw secretion predictions passed. Maximum TPM 1.63221 is below the TPM >= 2 RNA-support threshold.",
    "EffectorP: Non-effector."
  )
)
annotation <- read_tsv(here("data", "annotation_support.tsv"), show_col_types = FALSE)

read_ids <- function(file) readLines(file)
first_number <- function(x) as.numeric(str_match(x, "([0-9.]+)")[, 2])
fasta_ids <- function(file) sub(" .*", "", names(readAAStringSet(file)))

build_sheet <- function(assembly, rnaseq) {
  out <- file.path(secretome_dir, assembly)

  genes <- as_tibble(readGFF(file.path(helixer_dir, paste0(assembly, ".gff")), filter = list(type = "gene"))) |>
    transmute(gene_id = as.character(ID), contig = as.character(seqid), start, end, strand = as.character(strand))

  proteins <- readAAStringSet(file.path(helixer_dir, paste0(assembly, ".faa")))
  proteins <- tibble(
    protein_id = sub(" .*", "", names(proteins)),
    protein_length_aa = width(AAStringSet(sub("[.*]$", "", proteins)))
  ) |>
    mutate(gene_id = str_remove(protein_id, "[.]\\d+$"))

  tpm <- read_tsv(file.path(rnaseq_dir, rnaseq, "star_salmon", "salmon.merged.gene_tpm.tsv"),
                  show_col_types = FALSE) |>
    select(-gene_name) |>
    rename_with(~ str_c("TPM_", .x), -gene_id)

  signalp <- read_tsv(file.path(out, "signalp6", "prediction_results.txt"), skip = 2, col_names = FALSE,
                      col_types = "ccddc") |>
    transmute(protein_id = X1, SignalP6_prediction = X2, SignalP6_SP_probability = X4,
              SignalP6_cleavage_site = first_number(X5))
  signalp_pass <- read_ids(file.path(out, "signalp_cs10-40.ids"))

  targetp <- read_tsv(file.path(out, "targetp2", paste0(assembly, "_summary.targetp2")), skip = 2,
                      col_names = FALSE, col_types = "ccdddc") |>
    transmute(protein_id = X1, TargetP2_prediction = X2, TargetP2_mTP_probability = X5)
  no_mtp <- read_ids(file.path(out, "signalp_no_mtp.ids"))

  topo <- read_lines(file.path(out, "deeptmhmm", "predicted_topologies.3line"))
  deeptmhmm <- tibble(header = topo[str_starts(topo, ">")]) |>
    transmute(protein_id = str_match(header, "^>(\\S+)")[, 2],
              DeepTMHMM_topology = str_trim(str_match(header, "\\|\\s*(.+)$")[, 2]))
  tm_after_cs <- read_ids(file.path(out, "deeptmhmm_tm.ids"))
  no_tm <- read_ids(file.path(out, "signalp_no_mtp_no_tm.ids"))

  netgpi <- read_tsv(file.path(out, "netgpi.tsv"), show_col_types = FALSE) |>
    transmute(protein_id = id, NetGPI_GPI_anchored = if_else(is.gpi, "yes", "no"), NetGPI_omega_site = omega_site)
  soluble <- read_ids(file.path(out, "soluble_secretome.ids"))

  effectorp <- read_tsv(file.path(out, "effectorp3.tsv"), comment = "#", col_names = FALSE, col_types = "ccccc") |>
    transmute(protein_id = X1, EffectorP3_prediction = X5, EffectorP3_cytoplasmic = first_number(X2),
              EffectorP3_apoplastic = first_number(X3), EffectorP3_non_effector = first_number(X4))
  effectors <- setdiff(fasta_ids(file.path(out, "effectorp3_effectors.faa")), names(curation_notes))

  sheet <- proteins |>
    left_join(genes, by = "gene_id") |>
    left_join(annotation |> select(protein_id = id, annotation_source = source,
                                   functional_description = Description, max_TPM = max_tpm,
                                   RNA_supported_TPM_ge_2 = rna_supported_tpm_ge_2), by = "protein_id") |>
    left_join(tpm, by = "gene_id") |>
    left_join(signalp, by = "protein_id") |>
    mutate(SignalP_cleavage_10_40 = if_else(protein_id %in% signalp_pass, "yes", "no")) |>
    left_join(targetp, by = "protein_id") |>
    left_join(deeptmhmm, by = "protein_id") |>
    mutate(DeepTMHMM_TM_after_cleavage = case_when(protein_id %in% tm_after_cs ~ "yes",
                                                   protein_id %in% no_tm ~ "no",
                                                   TRUE ~ not_tested)) |>
    left_join(netgpi, by = "protein_id") |>
    mutate(soluble_secretome = if_else(protein_id %in% setdiff(soluble, names(curation_notes)), "yes", "no"),
           curation_note = unname(curation_notes[protein_id])) |>
    left_join(effectorp, by = "protein_id") |>
    mutate(across(c(TargetP2_prediction, DeepTMHMM_topology, NetGPI_GPI_anchored, EffectorP3_prediction),
                  ~ replace_na(.x, not_tested))) |>
    select(gene_id, protein_id, contig, start, end, strand, protein_length_aa, annotation_source,
           functional_description, starts_with("TPM_"), max_TPM, RNA_supported_TPM_ge_2,
           starts_with("SignalP"), starts_with("TargetP"), starts_with("DeepTMHMM"), starts_with("NetGPI"),
           soluble_secretome, starts_with("EffectorP"), curation_note) |>
    arrange(contig, start)
}

step_counts <- function(assembly) {
  out <- file.path(secretome_dir, assembly)
  n_ids <- function(file) length(readLines(file.path(out, file)))
  soluble <- readLines(file.path(out, "soluble_secretome.ids"))
  tibble(isolate = assembly, proteins = length(fasta_ids(file.path(helixer_dir, paste0(assembly, ".faa")))),
         signalp_cs10_40 = n_ids("signalp_cs10-40.ids"), no_mtp = n_ids("signalp_no_mtp.ids"),
         no_tm = n_ids("signalp_no_mtp_no_tm.ids"), gpi_anchored = n_ids("netgpi_gpi.ids"),
         curated_out = sum(soluble %in% names(curation_notes)),
         soluble_secretome = sum(!soluble %in% names(curation_notes)),
         effectorp3_effectors = sum(!fasta_ids(file.path(out, "effectorp3_effectors.faa")) %in% names(curation_notes)))
}

sheets <- setNames(map2(isolates$assembly, isolates$rnaseq, build_sheet), isolates$sheet)
write_xlsx(sheets, here("data", "gene_annotation_summary.xlsx"))

counts <- map_dfr(counted_assemblies, step_counts)
write_tsv(counts, file.path(secretome_dir, "secretome_counts.tsv"))
write_tsv(counts, here("data", "secretome_counts.tsv"))

read_repeatmasker_tbl <- function(assembly) {
  lines <- readLines(file.path(hardmask_dir, paste0(assembly, "_masked"), paste0(assembly, ".fasta.tbl")))
  bp_pct <- function(pattern) {
    line <- str_subset(lines, pattern)[1]
    pct <- str_match(line, "\\(\\s*([0-9.]+) %\\)|\\s([0-9.]+) %$")
    c(bp = as.numeric(str_match(line, "([0-9]+) bp")[, 2]), pct = as.numeric(coalesce(pct[, 2], pct[, 3])))
  }
  masked <- bp_pct("^bases masked:")
  ltr <- bp_pct("^   LTR elements:")
  uncl <- bp_pct("^Unclassified:")
  tibble(assembly = assembly, total_bp = as.numeric(str_match(str_subset(lines, "^total length:")[1], "([0-9]+) bp")[, 2]),
         masked_bp = masked[["bp"]], masked_pct = masked[["pct"]], ltr_bp = ltr[["bp"]], ltr_pct = ltr[["pct"]],
         unclassified_bp = uncl[["bp"]], unclassified_pct = uncl[["pct"]])
}
write_tsv(map_dfr(c("Peronospora_effusa_UA202013_star", isolates$assembly), read_repeatmasker_tbl),
          here("data", "repeatmasker_summary.tsv"))

rnaseq_rates <- map_dfr(isolates$rnaseq, \(rnaseq) {
  logs <- sort(list.files(file.path(rnaseq_dir, rnaseq, "star_salmon", "log"), pattern = "\\.Log\\.final\\.out$", full.names = TRUE))
  map_dfr(logs, \(f) {
    x <- readLines(f)
    pct <- \(key) parse_number(str_subset(x, fixed(key))[1])
    u <- pct("Uniquely mapped reads %")
    m <- pct("% of reads mapped to multiple loci")
    tibble(isolate = rnaseq, library = sub("\\.Log\\.final\\.out$", "", basename(f)),
           unique_pct = u, multi_pct = m, total_mapped_pct = round(u + m, 2))
  })
})
write_tsv(rnaseq_rates, here("data", "rnaseq_mapping_rates.tsv"))
