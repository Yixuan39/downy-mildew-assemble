# Assembly benchmarking

Compares five strategies across four downy mildew HiFi libraries (`UA202013`, `MSU1`, `SC1982`, `OR502AA` — `hifiasm`, `hifiasm + BLASTN`, `hifiasm + FCS-GX`, `metaMDBG + FCS-GX`, and `targetasm 1.0.0` with and without `60x` downsampling; 23 runs) plus cross-phylum validation on *Plasmodiophora brassicae* Pb3A (`SRR28122731` vs T2T reference `GCA_036867785.1`).

Scripts include Hazel `#SBATCH` headers (`64` CPUs, `512G` RAM on `turin&epyc9655`, `compute_partners` / `p_brc`, staging `FCS-GX` and `nt` to `/scratch`) and `benchmark.config` for dedicated single-node `targetasm` benchmark runs. Run in order:

1. `fetch-inputs.sh` (`xfer`): downloads public Pb3A benchmark inputs, clones/pulls `targetasm 1.0.0`, and pulls BioContainer Singularity `.img` images.
2. `hifiasm.sh`, `metamdbg-fcsgx.sh`, `targetasm.sh`: primary assembly arms.
3. `hifiasm-blastn.sh`, `hifiasm-fcsgx.sh`: post-assembly filtering baselines (runtime sums upstream `hifiasm` + filtering).
4. `fasta-quality-table.sh`: `targetasm 1.0.0 --fasta` QC (`compleasm` + `QUAST`) across all 23 oomycete assemblies → `data/benchmark_qc/{quality_all_benchmarking,runtime}.tsv`.
5. `pb3a.sh`: `hifiasm` vs `targetasm 1.0.0` (`~60x`) on Pb3A → `data/benchmark_qc/pb3a_{compleasm,busco,quast_ref,runtime}.tsv`.
