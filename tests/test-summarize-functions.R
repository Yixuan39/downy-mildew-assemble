# Unit test for vectorized functional annotation priority in summarize-functions.R
suppressPackageStartupMessages({
  library(tidyverse)
  library(here)
})

source(here("workflow", "functional-annotation", "summarize-functions.R"))

proteins <- c("p1", "p2", "p3", "p4")

eggnog <- tibble(
  `#query` = c("p1", "p1", "p2"),
  evalue = c(1e-20, 1e-50, 1e-30),
  Description = c("Minor hit.", "Best kinase domain.", "-"),
  Preferred_name = c("-", "KIN1", "-")
)

interpro <- tibble(
  seqid = c("p2", "p3"),
  score = c(1e-25, 1e-5), # p3 fails 1e-10 cutoff
  Name = c("PF0001", "PF0002"),
  signature_desc = c("WD40 repeat.", NA_character_)
)

blastp <- tibble(
  qseqid = c("p3", "p3"),
  sseqid = c("XP_1", "XP_2"),
  sspecies = c("Peronospora effusa", "Phytophthora sojae"),
  evalue = c(1e-40, 1e-30),
  length = c(100, 300),
  slen = c(400, 400) # XP_1 fails 50% subject coverage; XP_2 passes
)

res <- assign_sample_functions(proteins, eggnog, interpro, blastp)

stopifnot(
  identical(res$id, proteins),
  identical(res$source, c("eggnog", "interproscan", "blastp", "unannotated")),
  identical(
    res$Description,
    c(
      "domain-containing protein (KIN1)",
      "WD40 repeat. (PF0001)",
      "Homology to Phytophthora sojae predicted protein XP_2",
      "Hypothetical protein of unknown function"
    )
  )
)
cat("Vectorized functional-annotation priority tests: OK\n")
