#!/bin/bash
#SBATCH --job-name=tidk_telomeres
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=02:00:00

set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

out="$PROJECT_DATA/results/telomeres"
mkdir -p "$out" "$REPO_ROOT/data/tidk_telomeres" "$REPO_ROOT/figures"

for fasta in "$PROJECT_DATA/results/assembly-qc/nuclear"/*.fasta.gz; do
    sample="$(basename "$fasta" .fasta.gz)"
    dir="$out/$sample"
    mkdir -p "$dir" "$REPO_ROOT/data/tidk_telomeres/$sample"

    seqkit seq -m 1000000 -w 0 "$fasta" > "$dir/$sample.fa"
    seqkit fx2tab -n -l "$dir/$sample.fa" > "$dir/lengths.tsv"
    mamba run -n tidk tidk search -s TTTAGGG -w 10000 -o "$sample.TTTAGGG" -d "$dir" "$dir/$sample.fa"
    cp "$dir/$sample.TTTAGGG_telomeric_repeat_windows.tsv" "$dir/lengths.tsv" "$REPO_ROOT/data/tidk_telomeres/$sample/"
done

mamba run -n downy-report Rscript "$SCRIPT_DIR/plot-tidk-telomeres.R"
