# Assembly QC

- `prepare-assemblies.R`: `targetasm` assemblies → renamed, nuclear-presplit, and mitochondrial FASTA in `results/assembly-qc/`.
- `blastn-find-mito.sh`: published genomes → mitochondrial BLAST hits in `results/assembly-qc/reference-mito-hits/`.
- `ncbi-screen.sh`: SC1982 nuclear-presplit FASTA → finalized nuclear FASTA (473 contigs, 102,862,537 bp; removes two NCBI-flagged bacterial contigs and splits `Pcub-SC1982_002` at an artificial gap). Supporting review evidence is in [ncbi-response/](../../ncbi-response/README.md).
- `export-contig-metrics.R`: mitochondrial and finalized nuclear FASTA → `data/mitochondrial_contigs_detail.tsv` and `data/nuclear_contig_lengths.tsv`.
- `qc-final-assemblies.sh` and `qc-published-genomes.sh`: assembly FASTA → `targetasm --fasta` (`QUAST` + `compleasm 0.2.10`) quality tables in `data/`.
- `qc-busco-compleasm.sh`: finalized nuclear genomes and Helixer proteomes → paired `BUSCO 5.8.2` and `compleasm 0.2.10` (`stramenopiles_odb12`) summary table `data/qc_final_assemblies/busco_compleasm_summary.tsv`.
- `compare-ua202013.sh` and `summarize-assembly-alignment.py`: compares the `targetasm` reassembly `UA202013*` against the published T2T `UA202013` nuclear reference using `quast -r` and CIGAR-level `minimap2 -x asm5 -c --eqx` alignment (`data/ua202013_comparison/`) to quantify reference recovery, aligned query coverage, and repeat enrichment in unaligned sequence.
- `summarize-mitogenomes.py`: `data/mt_linkage/14_mitochondrial_genomes.gb` → annotated CDS/rRNA/tRNA counts and anticodon amino-acid verification tables (`data/mt_linkage/mitogenome_feature_summary.tsv` and `focal_trna_anticodons.tsv`).
- `mt-linkage-plot.sh`: `data/mt_linkage/14_mitochondrial_genomes.gb` → mitochondrial linkage plot in `results/assembly-qc/mt-linkage/`, manuscript exports `figures/Figure_6.{pdf,png}`, and intermediate tables in `data/mt_linkage/`.
