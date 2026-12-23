#!/bin/bash
#SBATCH --job-name=benchmark_fetch
#SBATCH --partition=xfer
#SBATCH --qos=xfer
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=2-00:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
PB3A_DIR="$PROJECT_DATA/inputs/pb3a"
mkdir -p "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR" "$NXF_SINGULARITY_CACHEDIR" "$PROJECT_DATA/software" "$PB3A_DIR"

curl -fL --retry 5 -C - -o "$PB3A_DIR/Pb3A.fastq.gz" \
    "https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR281/031/SRR28122731/SRR28122731.fastq.gz"
curl -fL --retry 5 -C - -o "$PB3A_DIR/GCA_036867785.1.fna.gz" \
    "https://ftp.ncbi.nlm.nih.gov/genomes/all/GCA/036/867/785/GCA_036867785.1_ASM3686778v1/GCA_036867785.1_ASM3686778v1_genomic.fna.gz"

rm -rf "$PROJECT_DATA/software/targetasm"
git clone --depth 1 --branch 1.0.0 https://github.com/Yixuan39/targetasm.git "$PROJECT_DATA/software/targetasm"
nextflow pull Yixuan39/targetasm -r 1.0.0

for image in \
    quay.io/biocontainers/hifiasm:0.25.0--h5ca1c30_0 \
    quay.io/biocontainers/gfatools:0.5.5--h577a1d6_0 \
    quay.io/biocontainers/blast:2.14.1--pl5321h6f7f691_0 \
    quay.io/biocontainers/ncbi-fcs-gx:0.5.5--h9948957_0 \
    quay.io/biocontainers/metamdbg:1.2--h077b44d_0 \
    quay.io/biocontainers/minimap2:2.28--h577a1d6_4 \
    quay.io/biocontainers/samtools:1.22.1--h96c455f_0 \
    quay.io/biocontainers/rasusa:2.2.2--hc1c3326_0 \
    quay.io/biocontainers/compleasm:0.2.10--pyhdfd78af_0 \
    quay.io/biocontainers/busco:5.8.2--pyhdfd78af_0 \
    quay.io/biocontainers/quast:5.3.0--py313pl5321h5ca1c30_2 \
    quay.io/biocontainers/bedtools:2.31.1--hf5e1c6e_2 \
    quay.io/biocontainers/seqkit:2.10.0--h9ee0642_0 \
    quay.io/biocontainers/trnascan-se:2.0.12--pl5321h7b50bb2_2; do
    file="$NXF_SINGULARITY_CACHEDIR/${image//[\/:]/-}.img"
    [[ -s "$file" ]] || singularity pull "$file" "docker://$image"
done
