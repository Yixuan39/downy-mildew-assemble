# Assembly QC

- `prepare-assemblies.R`: `targetasm` assemblies → renamed, nuclear-presplit, and mitochondrial FASTA in `results/assembly-qc/`.
- `blastn-find-mito.sh`: published genomes → mitochondrial BLAST hits in `results/assembly-qc/reference-mito-hits/`.
- `ncbi-screen.sh`: SC1982 nuclear-presplit FASTA → finalized nuclear FASTA (473 contigs, 102,862,537 bp; removes two NCBI-flagged bacterial contigs and splits `Pcub-SC1982_002` at an artificial gap). Supporting review evidence is in [ncbi-response/](../../ncbi-response/README.md).
- `export-contig-metrics.sh`: mitochondrial and finalized nuclear FASTA → `SeqKit` (`seqkit fx2tab`) length, ambiguous-base, and GC tables `data/mitochondrial_contigs_detail.tsv` and `data/nuclear_contig_lengths.tsv`.
- `qc-final-assemblies.sh` and `qc-published-genomes.sh`: assembly FASTA → `targetasm --fasta` (`QUAST` + `compleasm 0.2.10`) quality tables in `data/`.
- `qc-busco-compleasm.sh`: finalized nuclear genomes and Helixer proteomes → paired `BUSCO 5.8.2` and `compleasm 0.2.10` (`stramenopiles_odb12`) summary table `data/qc_final_assemblies/busco_compleasm_summary.tsv`.
- `compare-ua202013.sh`: compares the `targetasm` reassembly `UA202013*` against the published T2T `UA202013` nuclear reference using reference-guided `QUAST 5.3.0 -r`, `SeqKit`, and `BEDTools 2.31.1` overlap against RepeatMasker annotations (`data/ua202013_comparison/`).
- `verify-mitogenome-trnas.sh`: `data/mt_linkage/split/*.fna` → `SeqKit` sequence statistics (`data/mt_linkage/mitogenome_seqkit_stats.tsv`) and `tRNAscan-SE 2.0` organellar (`-O`) tRNA and anticodon predictions (`data/mt_linkage/mitogenome_trnascan_se.tsv`).
- `mt-linkage-plot.sh`: `data/mt_linkage/14_mitochondrial_genomes.gb` → mitochondrial linkage plot in `results/assembly-qc/mt-linkage/`, manuscript exports `figures/Figure_6.{pdf,png}`, and intermediate tables in `data/mt_linkage/`.
