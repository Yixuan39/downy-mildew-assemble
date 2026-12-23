#!/bin/bash
#SBATCH --job-name=orthofinder
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=32
#SBATCH --mem=128G
#SBATCH --time=1-00:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

orthofinder -f "$PROJECT_DATA/results/synteny-orthology/tmp" -t "${SLURM_CPUS_PER_TASK:-32}" -X -o "$PROJECT_DATA/results/synteny-orthology/orthofinder"
