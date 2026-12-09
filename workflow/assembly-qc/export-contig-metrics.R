#!/usr/bin/env Rscript
# Export per-contig length, ambiguous-base, and GC summaries for partitioned mitochondrial
# candidates and finalized nuclear assemblies into data/mitochondrial_contigs_detail.tsv
# and data/nuclear_contig_lengths.tsv.
# Run: Rscript workflow/assembly-qc/export-contig-metrics.R
library(Biostrings)
library(here)

project_root <- path.expand(Sys.getenv("PROJECT_DATA", "~/project_data/downy"))
qc_root <- file.path(project_root, "results/assembly-qc")
mito_dir <- file.path(qc_root, "mitochondrial")
nuclear_dir <- file.path(qc_root, "nuclear")

assemblies <- c(
  "Peronospora_effusa_UA202013_star",
  "Pseudoperonospora_cubensis_MSU1",
  "Pseudoperonospora_cubensis_SC1982",
  "Pseudoperonospora_humuli_OR502AA"
)

summarize_fasta <- function(path, assembly, include_n = FALSE) {
  seqs <- readDNAStringSet(path)
  if (length(seqs) == 0) return(NULL)
  freq <- alphabetFrequency(seqs, baseOnly = FALSE)
  len <- width(seqs)
  gc_count <- freq[, "G"] + freq[, "C"]
  n_count <- if ("N" %in% colnames(freq)) freq[, "N"] else integer(length(seqs))
  acgt <- freq[, "A"] + freq[, "C"] + freq[, "G"] + freq[, "T"]
  gc_pct <- round(100 * gc_count / pmax(acgt, 1L), 2)
  if (include_n) {
    data.frame(
      assembly = assembly,
      contig = sub("\\s+.*$", "", names(seqs)),
      length_bp = as.integer(len),
      n_bp = as.integer(n_count),
      gc_pct = gc_pct,
      stringsAsFactors = FALSE
    )
  } else {
    data.frame(
      assembly = assembly,
      contig = sub("\\s+.*$", "", names(seqs)),
      length_bp = as.integer(len),
      gc_pct = gc_pct,
      stringsAsFactors = FALSE
    )
  }
}

mito_rows <- do.call(rbind, lapply(assemblies, function(a) {
  f <- file.path(mito_dir, paste0(a, ".fasta.gz"))
  stopifnot(file.exists(f))
  summarize_fasta(f, a, include_n = TRUE)
}))
write.table(mito_rows, here("data", "mitochondrial_contigs_detail.tsv"),
            sep = "\t", quote = FALSE, row.names = FALSE)

nuclear_rows <- do.call(rbind, lapply(assemblies, function(a) {
  f <- file.path(nuclear_dir, paste0(a, ".fasta.gz"))
  if (!file.exists(f)) f <- file.path(qc_root, "nuclear-presplit", paste0(a, ".fasta.gz"))
  stopifnot(file.exists(f))
  summarize_fasta(f, a, include_n = FALSE)
}))
write.table(nuclear_rows, here("data", "nuclear_contig_lengths.tsv"),
            sep = "\t", quote = FALSE, row.names = FALSE)
