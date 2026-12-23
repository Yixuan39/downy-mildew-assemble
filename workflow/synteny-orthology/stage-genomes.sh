#!/usr/bin/env bash
# Link Helixer GFF/protein pairs (4 focal + 11 comparison genomes) for GENESPACE.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

helixer="$PROJECT_DATA/results/repeatmask-gene-prediction"
genomes="$PROJECT_DATA/results/synteny-orthology/genomes"
for gff in "$helixer"/focal/helixer/*.gff "$helixer"/references/helixer/*/*.gff; do
    asm="$(basename "$gff" .gff)"
    mkdir -p "$genomes/$asm"
    ln -sfn "$gff" "$genomes/$asm/$asm.gff"
    ln -sfn "${gff%.gff}.faa" "$genomes/$asm/$asm.faa"
done
