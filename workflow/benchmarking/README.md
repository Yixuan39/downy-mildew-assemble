# Assembly benchmarking

The benchmark compares five strategies on four isolates (UA202013, MSU1, SC1982 and OR502AA): hifiasm, hifiasm + BLASTN, hifiasm + FCS-GX, metaMDBG + FCS-GX (targetasm's first round alone), and targetasm 0.1.0. MSU1 is also run through targetasm with read downsampling.

Every script is self-contained: its `#SBATCH` header carries all of the Slurm settings, and array tasks select the isolate. Submit each script with a plain `sbatch <script>` from this directory on Hazel, in the following order:

1. `fetch-inputs.sh` (xfer) prepares everything the offline jobs need. It copies the filtered HiFi reads and the July 2023 NCBI nt from BRC, pulls targetasm 0.1.0, and pulls every container image.
2. `hifiasm.sh`, `metamdbg-fcsgx.sh` and `targetasm.sh`. targetasm runs with Nextflow 25.10.2 ([env/nextflow25.yml](../../env/nextflow25.yml)) on all reads, and on downsampled reads for MSU1.
3. After hifiasm finishes, `hifiasm-blastn.sh` and `hifiasm-fcsgx.sh` filter its assembly. Their runtime is the hifiasm runtime plus their own steps.
4. After every arm finishes, `fasta-quality-table.sh` writes two tables to `data/benchmark_qc/`:
   - `quality_all_benchmarking.tsv`: compleasm 0.2.7 with Stramenopiles odb12, and QUAST 5.3.0.
   - `runtime.tsv`: each arm's `Total`.

Every arm gets 64 CPUs on a shared AMD EPYC 9655 (Turin) node (`compute_partners` partition, `p_brc` QOS) with a 10-day limit. Memory is 500 GB, or 512 GB for the arms that run FCS-GX. Each arm writes `results/benchmarking/<isolate>/<method>/` under `/share/callahanlabbio/yyang55/downy-benchmark`, containing the final `<isolate>.fasta.gz` and `timing.tsv` (seconds per step, then `Total`).

hifiasm, gfatools, metaMDBG and FCS-GX run from targetasm 0.1.0's images. BLAST+ 2.14.1 matches the original BRC run. Every FCS-GX arm uses the 2023-01-24 database and taxon 4762. FCS-GX reads its 470 GB database at random, so each FCS-GX arm first copies it to node-local disk (`/scratch`, reserved with `--tmp=500G`) and screens from the copy (`copy_gx_db`, counted in the runtime). Screened from `/share`, the same MSU1 metaMDBG assembly took 95 s in one run and 5 h in another, depending on what the node had cached. `fetch-paper-fcsgx-db.py DIR` downloads that FCS-GX database and checks the eight original sizes and MD5 values against the original `all.manifest` before writing `READY`.
