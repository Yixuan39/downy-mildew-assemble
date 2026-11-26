# Assembly QC

- `prepare-assemblies.R`: `targetasm` assemblies → renamed, nuclear-presplit, and mitochondrial FASTA in `results/assembly-qc/`.
- `blastn-find-mito.sh`: published genomes → mitochondrial BLAST hits in `results/assembly-qc/reference-mito-hits/`.
- `ncbi-screen.sh`: SC1982 nuclear-presplit FASTA → finalized nuclear FASTA (473 contigs, 102,862,537 bp; removes two NCBI-flagged bacterial contigs). Supporting review evidence is in [ncbi-response/](../../ncbi-response/README.md).
- `qc-final-assemblies.sh` and `qc-published-genomes.sh`: assembly FASTA → quality tables in `data/`.
- `compare-ua202013.sh`: compares the `targetasm` reassembly `UA202013*` against the published T2T `UA202013` nuclear reference using `quast -r`, `minimap2 -cx asm5`, `seqkit`, and `bedtools` (`merge`/`subtract`/`intersect`) to quantify reference recovery, aligned query coverage, and repeat enrichment in unaligned sequence.
- `mt-linkage-plot.sh`: `data/mt_linkage/14_mitochondrial_genomes.gb` → mitochondrial linkage plot in `results/assembly-qc/mt-linkage/`, manuscript exports `figures/Figure_6.{pdf,png}`, and intermediate tables in `data/mt_linkage/`.
