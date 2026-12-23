#!/usr/bin/env bash
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

presplit_dir="$PROJECT_DATA/results/assembly-qc/nuclear-presplit"
nuclear_dir="$PROJECT_DATA/results/assembly-qc/nuclear"
assembly_in="${1:-$presplit_dir/Pseudoperonospora_cubensis_SC1982.fasta.gz}"
assembly_out="${2:-$nuclear_dir/Pseudoperonospora_cubensis_SC1982.fasta.gz}"
mkdir -p "$(dirname "$assembly_out")"

if [[ $# -eq 0 ]]; then
  for f in "$presplit_dir"/*.fasta.gz; do
    [[ "$(basename "$f")" == Pseudoperonospora_cubensis_SC1982.fasta.gz ]] || cp -f "$f" "$nuclear_dir/"
  done
fi

# NCBI's SUB16446400 contamination screen excluded these two whole contigs (CFB group bacteria)
# and split Pcub-SC1982_002 across an internal gap while preserving contig order.
drop_contigs=(Pcub-SC1982_037 Pcub-SC1982_071)
idx=$(seqkit fx2tab -n -i "$assembly_in" | grep -nx "Pcub-SC1982_002" | cut -d: -f1)

{
  seqkit range -r "1:$((idx - 1))" "$assembly_in"
  seqkit grep -p "Pcub-SC1982_002" "$assembly_in" | seqkit subseq -r 1:4523546 | seqkit replace -p '^.*$' -r "Pcub-SC1982_002"
  seqkit range -r "$((idx + 1)):-1" "$assembly_in"
  seqkit grep -p "Pcub-SC1982_002" "$assembly_in" | seqkit subseq -r 4531928:4835754 | seqkit replace -p '^.*$' -r "Pcub-SC1982_488"
} | seqkit grep -v -p "${drop_contigs[0]}" -p "${drop_contigs[1]}" | gzip -c > "$assembly_out"
