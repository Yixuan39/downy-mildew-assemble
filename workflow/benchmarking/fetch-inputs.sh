#!/bin/bash
#SBATCH --job-name=benchmark_fetch
#SBATCH --partition=xfer
#SBATCH --qos=xfer
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=2-00:00:00
#SBATCH --output=benchmark_fetch_%j.out
# Everything that needs the network, so compute jobs run completely offline on Hazel:
# filtered oomycete HiFi reads, July 2023 NCBI nt, Plasmodiophora brassicae Pb3A reads + T2T reference,
# targetasm 0.1.0, and every Singularity BioContainer image.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
NT_DIR="${NT_DIR:-/rsstu/users/b/bcallah/MIRA2/yyang55/blastDB/nt_July2023}"
NXF_ENV="${NXF_ENV:-/share/callahanlabbio/yyang55/envs/nextflow25}"  # env/nextflow25.yml
export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=false
export NXF_HOME="$PROJECT_DATA/.nextflow_home"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache"
export SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp"
export NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
mkdir -p "$NXF_HOME" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR" "$NXF_SINGULARITY_CACHEDIR" "$PROJECT_DATA/software"

brc=yyang55@brccluster2021.statgen.ncsu.edu
reads=results/read-filtering-screening/reads

mkdir -p "$PROJECT_DATA/$reads/UA202013" "$PROJECT_DATA/$reads/focal" "$NT_DIR" "$PROJECT_DATA/inputs/reference-genomes"
if [[ ! -s "$PROJECT_DATA/$reads/UA202013/UA202013.fastq.gz" ]]; then
    rsync -a --partial "$brc:project_data/downy/$reads/UA202013/UA202013.fastq.gz" "$PROJECT_DATA/$reads/UA202013/"
fi
for iso in MSU1 SC1982 Phumuli; do
    if [[ ! -s "$PROJECT_DATA/$reads/focal/Quesada_SQIIe_${iso}.fastq.gz" ]]; then
        rsync -a --partial "$brc:project_data/downy/$reads/focal/Quesada_SQIIe_${iso}.fastq.gz" "$PROJECT_DATA/$reads/focal/"
    fi
done
if [[ "$(find -L "$PROJECT_DATA/inputs/reference-genomes" -maxdepth 1 -type f -name '*.fna.gz' 2>/dev/null | wc -l)" -lt 11 ]]; then
    rsync -aL --partial "$brc:project_data/downy/inputs/reference-genomes/" "$PROJECT_DATA/inputs/reference-genomes/"
fi
if [[ -d "$PROJECT_DATA/gb_revision/focal_inputs/nuclear" ]]; then
    mkdir -p "$PROJECT_DATA/results/assembly-qc/nuclear"
    for asm in Peronospora_effusa_UA202013_star Pseudoperonospora_cubensis_MSU1 Pseudoperonospora_cubensis_SC1982 Pseudoperonospora_humuli_OR502AA; do
        ln -sfn "$PROJECT_DATA/gb_revision/focal_inputs/nuclear/${asm}.fasta.gz" "$PROJECT_DATA/results/assembly-qc/nuclear/${asm}.fasta.gz"
    done
fi
if [[ -d "$PROJECT_DATA/gb_revision/focal_inputs/proteomes" ]]; then
    mkdir -p "$PROJECT_DATA/results/repeatmask-gene-prediction/focal/proteins"
    for asm in Peronospora_effusa_UA202013_star Pseudoperonospora_cubensis_MSU1 Pseudoperonospora_cubensis_SC1982 Pseudoperonospora_humuli_OR502AA; do
        ln -sfn "$PROJECT_DATA/gb_revision/focal_inputs/proteomes/${asm}.faa" "$PROJECT_DATA/results/repeatmask-gene-prediction/focal/proteins/${asm}.faa"
    done
fi
if [[ ! -s "$NT_DIR/nt.nal" && ! -s "$NT_DIR/nt.00.nhr" ]]; then
    rsync -a --partial --exclude '*.tar.gz*' --exclude nohup.out "$brc:/home1/ncbi/July2023/nt/" "$NT_DIR/"
fi

# Plasmodiophora brassicae Pb3A adapter-cleaned HiFi reads (SRR28122731) and T2T reference (GCA_036867785.1)
PB3A_DIR="$PROJECT_DATA/inputs/pb3a"
mkdir -p "$PB3A_DIR" "$PROJECT_DATA/results/benchmarking/Pb3A"
if [[ -s "$PROJECT_DATA/gb_revision/pb3a/filtered/Pb3A.fastq.gz" ]]; then
    ln -sfn "$PROJECT_DATA/gb_revision/pb3a/filtered/Pb3A.fastq.gz" "$PB3A_DIR/Pb3A.fastq.gz"
fi
if [[ -s "$PROJECT_DATA/gb_revision/pb3a/ref/Pb3A_T2T.fna" ]]; then
    ln -sfn "$PROJECT_DATA/gb_revision/pb3a/ref/Pb3A_T2T.fna" "$PB3A_DIR/Pb3A_T2T.fna"
fi
for base_arm in hifiasm hifiasm_blastn hifiasm_fcsgx metamdbg_fcsgx; do
    if [[ -s "$PROJECT_DATA/gb_revision/pb3a/arms/${base_arm}/Pb3A.fasta.gz" && ! -s "$PROJECT_DATA/results/benchmarking/Pb3A/${base_arm}/Pb3A.fasta.gz" ]]; then
        mkdir -p "$PROJECT_DATA/results/benchmarking/Pb3A/${base_arm}"
        cp -a "$PROJECT_DATA/gb_revision/pb3a/arms/${base_arm}/Pb3A.fasta.gz" "$PROJECT_DATA/results/benchmarking/Pb3A/${base_arm}/"
        cp -a "$PROJECT_DATA/gb_revision/pb3a/arms/${base_arm}/timing.tsv" "$PROJECT_DATA/results/benchmarking/Pb3A/${base_arm}/"
    fi
done
if [[ ! -s "$PB3A_DIR/Pb3A.fastq.gz" ]]; then
    curl -fL --retry 5 -o "$PB3A_DIR/Pb3A.fastq.gz" \
        "ftp://ftp.sra.ebi.ac.uk/vol1/fastq/SRR281/031/SRR28122731/SRR28122731_subreads.fastq.gz" \
    || curl -fL --retry 5 -o "$PB3A_DIR/Pb3A.fastq.gz" \
        "ftp://ftp.sra.ebi.ac.uk/vol1/fastq/SRR281/031/SRR28122731/SRR28122731.fastq.gz"
fi
if [[ ! -s "$PB3A_DIR/Pb3A_T2T.fna" && ! -s "$PB3A_DIR/GCA_036867785.1.fna.gz" ]]; then
    curl -fL --retry 5 -o "$PB3A_DIR/GCA_036867785.1.fna.gz" \
        "https://ftp.ncbi.nlm.nih.gov/genomes/all/GCA/036/867/785/GCA_036867785.1_ASM3686778v1/GCA_036867785.1_ASM3686778v1_genomic.fna.gz"
fi

# Refresh targetasm 0.1.0 both as a lock-free checkout in $PROJECT_DATA/software/targetasm and in Nextflow's store
rm -rf "$PROJECT_DATA/software/targetasm"
git clone --depth 1 --branch 0.1.0 https://github.com/Yixuan39/targetasm.git "$PROJECT_DATA/software/targetasm"
nextflow drop -f Yixuan39/targetasm || true
nextflow pull Yixuan39/targetasm -r 0.1.0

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
