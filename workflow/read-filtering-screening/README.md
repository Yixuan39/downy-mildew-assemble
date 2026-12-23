# Read filtering and screening

All scripts run as 4-isolate Slurm arrays (`--array=0-3`, covering the three focal *Pseudoperonospora* libraries and *P. effusa* `UA202013`):

- `run-hifiadapterfilt.sh`: raw HiFi FASTQ → `results/read-filtering-screening/reads/`.
- `kraken2-pluspfp.sh`: filtered reads → `results/read-filtering-screening/taxonomy/`.
- `kat-seqkit-coverage-gc.sh`: filtered reads → `results/read-filtering-screening/coverage-gc/` for `analysis/read-distribution.Rmd`.
