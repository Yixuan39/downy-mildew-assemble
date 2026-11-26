library(tidyverse)
library(Biostrings)
library(rtracklayer)
library(here)

samples <- c(
  "Peronospora_effusa_UA202013_star",
  "Pseudoperonospora_cubensis_MSU1",
  "Pseudoperonospora_humuli_OR502AA",
  "Pseudoperonospora_cubensis_SC1982"
)
requested <- Sys.getenv("SAMPLE", "")
if (nzchar(requested)) {
  stopifnot(requested %in% samples)
  samples <- requested
}

project_root <- path.expand(Sys.getenv("PROJECT_DATA", "~/project_data/downy"))
base_dir <- file.path(project_root, "results/functional-annotation")
proteome_dir <- file.path(project_root, "results/repeatmask-gene-prediction/focal/helixer")
rnaseq_result_dir <- file.path(project_root, "results/rnaseq-support")

rnaseq_prefixes <- c(
  Peronospora_effusa_UA202013_star = NA_character_,
  Pseudoperonospora_cubensis_MSU1   = "Pcub_MSU1",
  Pseudoperonospora_humuli_OR502AA  = "Phum_OR502AA",
  Pseudoperonospora_cubensis_SC1982 = "Pcub_SC1982"
)

remove_final_period <- function(x) str_replace(str_trim(x), "\\.+$", "")
keep_first_sentence <- function(x) str_replace(x, "\\.\\s+.*$", "")

normalize_eggnog_description <- function(description) {
  cleaned <- coalesce(na_if(description, "-"), "unknown function") |>
    str_squish() |>
    remove_final_period()

  case_when(
    str_detect(cleaned, regex("\\bdomains?$", ignore_case = TRUE)) ~ "domain-containing protein",
    str_length(cleaned) > 50 ~ keep_first_sentence(cleaned),
    TRUE ~ cleaned
  )
}

format_blastp_description <- function(sseqid, sspecies) {
  sp <- str_squish(replace_na(sspecies, "N/A"))
  if_else(
    sp %in% c("N/A", ""),
    str_c("Homology to predicted protein ", sseqid),
    str_c("Homology to ", sp, " predicted protein ", sseqid)
  )
}

read_rnaseq_max_tpm <- function(rnaseq_dir, prefix) {
  if (is.na(prefix)) {
    return(tibble(gene_id = character(), max_tpm = double()))
  }
  tpm <- read_tsv(
    file.path(rnaseq_dir, prefix, "star_salmon", "salmon.merged.gene_tpm.tsv"),
    comment = "#",
    show_col_types = FALSE
  )
  sample_cols <- setdiff(names(tpm), c("gene_id", "gene_name"))
  mat <- as.matrix(mutate(select(tpm, all_of(sample_cols)), across(everything(), as.numeric)))
  row_max <- apply(mat, 1, max, na.rm = TRUE)
  tibble(
    gene_id = str_replace(tpm$gene_id, "\\.\\d+$", ""),
    max_tpm = if_else(is.infinite(row_max), NA_real_, row_max)
  )
}

assign_sample_functions <- function(protein_ids, eggnog_df, interpro_df, blastp_df) {
  best_eggnog <- eggnog_df |>
    filter(evalue < 1e-10, !is.na(Description), Description != "-") |>
    group_by(id = `#query`) |>
    slice_min(evalue, n = 1, with_ties = FALSE) |>
    ungroup() |>
    transmute(
      id,
      eggnog_desc = str_c(
        normalize_eggnog_description(Description),
        if_else(!is.na(Preferred_name) & Preferred_name != "-", str_c(" (", Preferred_name, ")"), "")
      )
    )

  best_interpro <- interpro_df |>
    filter(!is.na(score), score < 1e-10) |>
    group_by(id = seqid) |>
    slice_min(score, n = 1, with_ties = FALSE) |>
    ungroup() |>
    transmute(
      id,
      interpro_desc = case_when(
        !is.na(signature_desc) & !is.na(Name) ~ str_c(signature_desc, " (", Name, ")"),
        !is.na(signature_desc) ~ signature_desc,
        !is.na(Name) ~ str_c(Name, " domain-containing protein"),
        TRUE ~ "InterProScan hit with no functional description"
      )
    )

  best_blastp <- blastp_df |>
    filter(evalue < 1e-10, length / slen >= 0.5) |>
    group_by(id = qseqid) |>
    slice_min(evalue, n = 1, with_ties = FALSE) |>
    ungroup() |>
    transmute(id, blastp_desc = format_blastp_description(sseqid, sspecies))

  tibble(id = protein_ids) |>
    left_join(best_eggnog, by = "id") |>
    left_join(best_interpro, by = "id") |>
    left_join(best_blastp, by = "id") |>
    transmute(
      id,
      source = case_when(
        !is.na(eggnog_desc)   ~ "eggnog",
        !is.na(interpro_desc) ~ "interproscan",
        !is.na(blastp_desc)   ~ "blastp",
        TRUE                  ~ "unannotated"
      ),
      Description = remove_final_period(coalesce(
        eggnog_desc,
        interpro_desc,
        blastp_desc,
        "Hypothetical protein of unknown function"
      ))
    )
}

if (sys.nframe() == 0L) {
  annotation_support <- map_dfr(samples, function(sample) {
    message("Summarizing functions: ", sample)
    protein_ids <- sub(" .*", "", names(readAAStringSet(file.path(proteome_dir, paste0(sample, ".faa")))))

    eggnog_df <- read_tsv(
      file.path(base_dir, "eggnog-mapper", sample, paste0(sample, ".emapper.annotations")),
      comment = "##",
      show_col_types = FALSE
    )
    interpro_df <- readGFF(file.path(base_dir, "interproscan", sample, paste0(sample, ".faa.gff3"))) |>
      as.data.frame() |>
      as_tibble() |>
      transmute(
        seqid = as.character(seqid),
        score = as.numeric(score),
        Name = na_if(as.character(Name), "character(0)"),
        signature_desc = na_if(as.character(signature_desc), "character(0)")
      )
    blastp_df <- read_tsv(file.path(base_dir, "blastp", paste0(sample, ".tsv")), show_col_types = FALSE)

    assign_sample_functions(protein_ids, eggnog_df, interpro_df, blastp_df) |>
      mutate(isolate = sample, gene_id = str_replace(id, "\\.\\d+$", "")) |>
      left_join(read_rnaseq_max_tpm(rnaseq_result_dir, rnaseq_prefixes[[sample]]), by = "gene_id") |>
      mutate(rna_supported_tpm_ge_2 = !is.na(max_tpm) & max_tpm >= 2)
  }) |>
    select(id, isolate, gene_id, source, Description, max_tpm, rna_supported_tpm_ge_2)

  write_tsv(annotation_support, here("data", "annotation_support.tsv"))
}
