#!/usr/bin/env bash
# Check isolate dispatch and script-relative RNA-seq config without running analyses.
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
for command in nextflow python3; do
    printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$work/bin/$command"
    chmod +x "$work/bin/$command"
done
export PATH="$work/bin:$PATH" PROJECT_DATA="$work/data" DB_ROOT="$work/db"

for sample in MSU1 SC1982 OR502AA UA202013; do
    case "$sample" in
        MSU1) run=Quesada_SQIIe_MSU1; target=5400000000 ;;
        SC1982) run=Quesada_SQIIe_SC1982; target=5400000000 ;;
        OR502AA) run=Quesada_SQIIe_Phumuli; target=4800000000 ;;
        UA202013) run=UA202013; target= ;;
    esac
    output="$(cd / && bash "$repo/workflow/assembly/run-targetasm.sh" "$sample")"
    samplesheet="$work/data/results/assembly/$run/samplesheet.csv"
    [[ "$output" == *"--input"* && "$output" == *"$samplesheet"* ]]
    [[ "$output" != *"--reads"* && "$output" != *"--target_bases"* ]]
    [[ -f "$samplesheet" ]]
    sheet_content="$(cat "$samplesheet")"
    [[ "$sample" != UA202013 || "$sheet_content" == *"reads/UA202013/UA202013.fastq.gz"* ]]
    if [[ -n "$target" ]]; then [[ "$sheet_content" == *",$target"* ]]; else [[ "$sheet_content" == *"$run,"*"," ]]; fi
done

for sample in MSU1 SC1982 OR502AA; do
    output="$(cd / && bash "$repo/workflow/rnaseq-support/run-rnaseq.sh" "$sample")"
    [[ "$output" == *"$repo/workflow/rnaseq-support/config/samplesheet_$sample.csv"* ]]
    [[ "$output" == *"$repo/workflow/rnaseq-support/config/custom.config"* ]]
done
printf 'Launcher dispatch and script-relative paths: OK\n'

# Benchmark: a filtered baseline waits for the hifiasm Total and adds its own steps to it.
for runtime_bin in singularity apptainer; do
    printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = --output ] && : > "$2"; shift; done\n' > "$work/bin/$runtime_bin"
    chmod +x "$work/bin/$runtime_bin"
done
export PROJECT_DATA="$work/bench" REPO_ROOT="$work/repo" GX_DB="$work/db/all" LOCAL_DB="$work/local-db" SLURM_CPUS_PER_TASK=64 SLURM_ARRAY_TASK_ID=1
arms="$PROJECT_DATA/results/benchmarking/MSU1"
mkdir -p "$arms/hifiasm" "$work/db"
touch "$GX_DB.gxi" "$GX_DB.gxs"
printf '>c1\nACGT\n' | gzip > "$arms/hifiasm/MSU1.fasta.gz"
printf 'step\tseconds\nassembly\t100\n' > "$arms/hifiasm/timing.tsv"
if bash "$repo/workflow/benchmarking/hifiasm-fcsgx.sh" > /dev/null 2>&1; then exit 1; fi
printf 'Total\t100\n' >> "$arms/hifiasm/timing.tsv"
bash "$repo/workflow/benchmarking/hifiasm-fcsgx.sh" > /dev/null
awk -F'\t' 'NR == 2 && !($1 == "hifiasm" && $2 == 100) {exit 1} NR > 1 && $1 != "Total" {sum += $2}
    $1 == "Total" {total = $2} END {exit !(total == sum && NR == 6)}' "$arms/hifiasm_fcsgx/timing.tsv"

# The tables take one final FASTA per arm and skip Nextflow work files and the targetasm alias link.
for iso in UA202013 MSU1 SC1982 OR502AA; do
    for method in hifiasm hifiasm_blastn hifiasm_fcsgx metamdbg_fcsgx targetasm_no_downsample targetasm_downsample; do
        [[ "$iso" != UA202013 || "$method" != targetasm_downsample ]] || continue
        dir="$PROJECT_DATA/results/benchmarking/$iso/$method"
        [[ ! -e "$dir/timing.tsv" ]] || continue
        mkdir -p "$dir/work/a"
        touch "$dir/x.fasta.gz" "$dir/work/a/y.fasta.gz"
        printf 'step\tseconds\nTotal\t7\n' > "$dir/timing.tsv"
    done
done
ln -s x.fasta.gz "$arms/targetasm_downsample/MSU1.fasta.gz"
bash "$repo/workflow/benchmarking/fasta-quality-table.sh" > /dev/null
grep -q $'^MSU1\thifiasm_fcsgx\t' "$REPO_ROOT/data/benchmark_qc/runtime.tsv"
printf 'Benchmark runtime sums and table inputs: OK\n'
