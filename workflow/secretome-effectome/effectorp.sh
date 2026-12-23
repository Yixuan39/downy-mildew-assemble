#!/bin/bash
#SBATCH --job-name=effectorp
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-3
#SBATCH --cpus-per-task=4
#SBATCH --mem=8G
#SBATCH --time=02:00:00

# Stage 3 of 3. Drop NetGPI GPI-anchored proteins -> soluble secretome -> EffectorP 3.0.
set -euo pipefail

ASSEMBLIES=(
    Pseudoperonospora_cubensis_MSU1
    Pseudoperonospora_cubensis_SC1982
    Pseudoperonospora_humuli_OR502AA
    Peronospora_effusa_UA202013_star
)
ASM="${ASSEMBLIES[$SLURM_ARRAY_TASK_ID]}"

PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
SOFTWARE_ROOT="${SOFTWARE_ROOT:-/usr/local/usrapps/callahanlabbio/software}"
PROTEINS="$PROJECT_DATA/results/repeatmask-gene-prediction/focal/helixer/$ASM.faa"
OUT="$PROJECT_DATA/results/secretome-effectome/$ASM"
EFFECTORP="${EFFECTORP:-$SOFTWARE_ROOT/EffectorP-3.0/EffectorP.py}"

awk -F'\t' 'NR > 1 && $3 == "TRUE" {print $1}' "$OUT/netgpi.tsv" | sort -u > "$OUT/netgpi_gpi.ids"
comm -23 "$OUT/signalp_no_mtp_no_tm.ids" "$OUT/netgpi_gpi.ids" > "$OUT/soluble_secretome.ids"
seqkit grep -f "$OUT/soluble_secretome.ids" "$PROTEINS" > "$OUT/soluble_secretome.faa"

python3 "$EFFECTORP" -i "$OUT/soluble_secretome.faa" -o "$OUT/effectorp3.tsv" -E "$OUT/effectorp3_effectors.faa"
