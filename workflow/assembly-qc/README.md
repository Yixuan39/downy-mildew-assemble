# Assembly QC

- `prepare-assemblies.R`: targetasm assemblies → renamed, nuclear-presplit and mitochondrial FASTA in `results/assembly-qc/`.
- `blastn-find-mito.sh`: published genomes → mitochondrial BLAST hits in `results/assembly-qc/reference-mito-hits/`.
- `ncbi-screen.sh`: SC1982 nuclear-presplit FASTA → finalized nuclear FASTA (473 contigs, 102,862,537 bp). The other three `nuclear/` files are unchanged copies of `nuclear-presplit/`. The review evidence is in [ncbi-response/](../../ncbi-response/README.md).
- `qc-final-assemblies.sh` and `qc-published-genomes.sh`: assembly FASTA → quality tables in `data/`.
- `mt-linkage-plot.sh`: `data/mt_linkage/14_mitochondrial_genomes.gb` → mitochondrial linkage plot in `results/assembly-qc/mt-linkage/`, manuscript exports `figures/Figure_6.{pdf,png}`, and intermediate tables in `data/mt_linkage/`.

## UA202013 reference comparison

The review scripts operate in a separate run root and preserve the published reference and finalized nuclear assembly. `compare-ua202013.sh RUN_ROOT` runs minimap2 2.28 with both `asm5` and `asm10`, base-level CIGARs, and secondary alignments. Stage the helper `summarize-assembly-alignment.py` under `RUN_ROOT/code/`, minimap2 under `tools/`, and the following files under `inputs/`: `UA202013.reference.fasta.gz`, `UA202013.targetasm.nuclear.fasta.gz`, `UA202013.repeatmasker.out`, and `UA202013.helixer.gff`.

Coverage is the union of CIGAR columns consuming both sequences; insertions and deletions are excluded and overlapping alignments are counted once. Results distinguish all reported alignments from primary alignments, minimum block lengths of 1 and 10 kb, and identity thresholds of 95% and 99%. Both identity definitions are reported: matches divided by paired columns, and matches divided by the full gap-inclusive PAF block length. Large insertions can make an otherwise almost identical long alignment fail the latter filter. BED outputs are zero-based, half-open. Repeat overlap is a union; repeat-class overlaps are not additive. Predicted gene overlaps are descriptive annotation evidence.

`compare-ua202013-mummer.sh RUN_ROOT` provides an independent MUMmer 3.23 alignment with `--maxmatch -l 40 -c 500`, retaining all, many-to-many, and one-to-one alignments at the same length and identity thresholds. Set `MUMMER_LIB_DIR` to a compatible C++ library directory. Stage MUMmer under `tools/mummer-3.23/` and both summarizers under `code/`. Its coordinate-span coverage includes small internal gaps and therefore is not exactly the same quantity as CIGAR paired-base coverage.

`check-ua202013-read-support.sh RUN_ROOT` maps the original UA202013 HiFi reads with minimap2 `map-hifi`, excludes secondary and supplementary records, and reports samtools 1.23.1 coverage at MAPQ 0 and 20. It also checks contig 13 against all other assembled contigs. Prepare `inputs/UA202013.fastq.gz`, `tools/samtools-1.23.1.img`, and the paired-column coverage results first. `characterize-ua202013.py RUN_ROOT` summarizes repeat enrichment, existing protein homology, large CIGAR indels, and overlapping primary alignments on the reference.

After mapping and characterization, `check-ua202013-insertion-support.py RUN_ROOT` refreshes region depths from paired-column coverage and examines the largest insertion in contig 13. A junction-supporting primary read must cover at least 900 paired bases in each adjacent 1 kb flank. Counts are reported at MAPQ 0 and 20; they are local junction evidence rather than validation of the entire insertion.

`check-ua202013-local-alleles.py RUN_ROOT` extracts primary locus reads and maps them competitively to inserted and empty local structures with 2 kb flanks. It requires 99% paired-column identity and 900 paired bases per adjacent 1 kb window. This is a descriptive check of both junction structures, with locus-selection and mapping caveats; it does not call a diploid genotype or estimate allele frequency.

Neither an unaligned region nor a net length increase establishes biological novelty, contamination, or assembly correctness. Read coverage in repeated regions depends on mapping ambiguity. Protein homology and predicted genes do not validate complete gene structures. The review run records the preliminary gap-inclusive analysis separately from the paired-column analysis.
