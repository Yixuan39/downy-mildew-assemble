# Assembly QC

- `prepare-assemblies.R`: `targetasm` assemblies → renamed, nuclear-presplit, and mitochondrial FASTA in `results/assembly-qc/`.
- `blastn-find-mito.sh`: published genomes → mitochondrial BLAST hits.
- `ncbi-screen.sh`: SC1982 nuclear-presplit FASTA → finalized nuclear FASTA (see [ncbi-response/](../../ncbi-response/README.md)).
- `export-contig-metrics.sh`: mitochondrial and nuclear FASTA → `SeqKit` per-contig tables in `data/`.
- `qc-assemblies.sh`: finalized focal (`4`) and published (`11`) genome FASTA → `targetasm 1.0.0 --fasta` (`QUAST`, `compleasm`, `BUSCO`) tables in `data/`.
- `qc-busco-compleasm.sh`: Helixer proteomes → `BUSCO` and `compleasm` tables in `data/qc_final_assemblies/`.
- `compare-ua202013.sh`: `UA202013*` vs published T2T `UA202013` (`QUAST -r`, `SeqKit`, `BEDTools`) → `data/ua202013_comparison/`.
- `mt-linkage-plot.R` and `verify-mitogenome-trnas.sh`: 14 mitogenomes → `figures/Figure_6.{pdf,png}` and `SeqKit` / `tRNAscan-SE` tables in `data/mt_linkage/`.
- `export-additional-files.R`: exports *Genome Biology* `Additional_file_{1..4}` into `supplementary_files/`.
