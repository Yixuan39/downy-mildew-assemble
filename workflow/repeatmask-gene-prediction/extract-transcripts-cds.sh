#!/usr/bin/env bash
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

GENOME_DIR="$PROJECT_DATA/results/assembly-qc/nuclear"
RESULT_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/focal/helixer"
TMP_DIR="$(mktemp -d "$RESULT_DIR/tmp.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# Spliced transcripts and CDS come from the unmasked assembly so they carry no masked bases.
for gff in "$RESULT_DIR"/*.gff; do
    BASENAME="$(basename "$gff" .gff)"
    gzip -dc "$GENOME_DIR/$BASENAME.fasta.gz" > "$TMP_DIR/$BASENAME.fasta"
    gffread "$gff" -g "$TMP_DIR/$BASENAME.fasta" \
        -w "$RESULT_DIR/$BASENAME.transcripts.fna" \
        -x "$RESULT_DIR/$BASENAME.cds.fna"
done
