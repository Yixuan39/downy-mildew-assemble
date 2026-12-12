# Manuscript analyses

The R Markdown reports read cached tables in `data/` (or raw cluster outputs under `$PROJECT_DATA/results/` when present) and write manuscript tables in `data/` and figures in `figures/`. All reports render standalone on macOS or Linux without cluster access.

| Analysis | Source | Rendered report |
|---|---|---|
| Read distribution and taxonomy | [Rmd](read-distribution.Rmd) | [HTML](https://yixuan39.github.io/downy-mildew-assemble/analysis/read-distribution.html) |
| Assembly benchmarking | [Rmd](benchmark.Rmd) | [HTML](https://yixuan39.github.io/downy-mildew-assemble/analysis/benchmark.html) |
| Final assembly quality | [Rmd](final-assembly.Rmd) | [HTML](https://yixuan39.github.io/downy-mildew-assemble/analysis/final-assembly.html) |
| Gene annotation, RNA-seq support, and effectors | [Rmd](gene-annotation-report.Rmd) | [HTML](https://yixuan39.github.io/downy-mildew-assemble/analysis/gene-annotation-report.html) |
| Reference genome quality | [Rmd](ref-genome-quality.Rmd) | [HTML](https://yixuan39.github.io/downy-mildew-assemble/analysis/ref-genome-quality.html) |
| Synteny and orthology | [Rmd](synteny-analysis.Rmd) | [HTML](https://yixuan39.github.io/downy-mildew-assemble/analysis/synteny-analysis.html) |

Unit tests:
- `analysis/test-read-kreport.R`: verifies the Kraken2 report parser used by `read-distribution.Rmd`.
- `tests/test-summarize-functions.R`: verifies vectorized functional-annotation priority in `workflow/functional-annotation/summarize-functions.R`.
- `tests/test_assembly_alignment.py`: verifies CIGAR paired-base reciprocal alignment coverage (`summarize-assembly-alignment.py`) and mitochondrial feature/tRNA anticodon verification (`summarize-mitogenomes.py`).
- `tests/check-launchers.sh`: verifies launcher CLI dispatch and benchmark runtime/table aggregation.
