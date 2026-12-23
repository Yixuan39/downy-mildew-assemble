# Functional annotation

`protein-diamond-blastp.sh`, `protein-eggnog.sh` and `protein-interproscan.sh` annotate Helixer proteins under `results/functional-annotation/`. `summarize-functions.R` joins these annotations with RNA-seq TPM into `data/annotation_support.tsv`. `build-gene-table.R` (env `R`) writes `data/gene_annotation_summary.xlsx` (one sheet per focal isolate), `data/secretome_counts.tsv` (and `results/secretome-effectome/secretome_counts.tsv`), `data/repeatmasker_summary.tsv`, and `data/rnaseq_mapping_rates.tsv`.

`build-gene-table.R` applies the manuscript curation to both outputs: `Pcub-MSU1_003_000782.1` is excluded from the final soluble secretome as a suspected gene-model artifact, with the reason in `curation_note` and raw tool predictions retained. The uncurated pipeline contains 799 MSU1 secretome proteins, versus 798 after curation. Predicted gene and effector counts are unchanged.
