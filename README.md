# Metagenome-guided genome assembly of downy mildew pathogens

Code, derived data, and figures for *Not Simply Contaminated: Metagenome-Guided Assembly Enables High-Quality Downy Mildew Genomes*. Assemblies were generated with [targetasm](https://github.com/Yixuan39/targetasm) (`1.0.0`).

| Isolate | Species |
|---|---|
| MSU-1 (`MSU1` in file/contig prefixes) | *Pseudoperonospora cubensis* (Clade 2) |
| SC1982 | *Pseudoperonospora cubensis* (Clade 1) |
| OR502AA | *Pseudoperonospora humuli* |
| UA202013 | *Peronospora effusa* |

- [workflow/](workflow/README.md): scripts from read processing through assembly, annotation, and comparison
- [analysis/](analysis/README.md): manuscript analyses and rendered HTML reports
  - [Read distribution and taxonomy](https://yixuan39.github.io/downy-mildew-assemble/analysis/read-distribution.html)
  - [Assembly benchmarking](https://yixuan39.github.io/downy-mildew-assemble/analysis/benchmark.html)
  - [Final assembly quality](https://yixuan39.github.io/downy-mildew-assemble/analysis/final-assembly.html)
  - [Gene annotation, RNA-seq support, and effectors](https://yixuan39.github.io/downy-mildew-assemble/analysis/gene-annotation-report.html)
  - [Reference genome quality](https://yixuan39.github.io/downy-mildew-assemble/analysis/ref-genome-quality.html)
  - [Synteny and orthology](https://yixuan39.github.io/downy-mildew-assemble/analysis/synteny-analysis.html)
- [data/](data/): derived tables and evidence
- [figures/](figures/README.md): manuscript figures by Figure number
- [env/](env/): Conda/Mamba tool environment specifications
- [ncbi-response/](ncbi-response/README.md): NCBI submission contamination and genome-size review

Cluster inputs and full intermediate outputs use `$PROJECT_DATA` (default `/share/callahanlabbio/$USER/downy` on NC State Hazel); manuscript tables and figures are archived under `data/` and `figures/`. Sequence accessions and Zenodo archive DOIs are listed in the manuscript.

Photographs in `figures/Figure_1.*` are courtesy of Matthew Bertone (NC State University Plant Disease and Insect Clinic).
