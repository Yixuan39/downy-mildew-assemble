#!/bin/bash
#SBATCH --job-name=benchmark_fetch
#SBATCH --partition=xfer
#SBATCH --qos=xfer
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=2-00:00:00
#SBATCH --output=benchmark_fetch_%j.out
# Everything that needs the network, so the benchmark jobs can run offline: the filtered HiFi reads
# and the July 2023 NCBI nt from BRC (Hazel's SSH key is authorized there), targetasm 0.1.0, and
# every container image. Files that are already complete are skipped.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
NT_DIR="${NT_DIR:-/rsstu/users/b/bcallah/MIRA2/yyang55/blastDB/nt_July2023}"
NXF_ENV=/share/callahanlabbio/yyang55/envs/nextflow25  # env/nextflow25.yml
export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=false
brc=yyang55@brccluster2021.statgen.ncsu.edu
reads=results/read-filtering-screening/reads

mkdir -p "$PROJECT_DATA/$reads/UA202013" "$PROJECT_DATA/$reads/focal" "$PROJECT_DATA/images" "$NT_DIR"
rsync -a --partial "$brc:project_data/downy/$reads/UA202013/UA202013.fastq.gz" "$PROJECT_DATA/$reads/UA202013/"
rsync -a --partial "$brc:project_data/downy/$reads/focal/Quesada_SQIIe_"{MSU1,SC1982,Phumuli}.fastq.gz "$PROJECT_DATA/$reads/focal/"
rsync -a --partial --exclude '*.tar.gz*' --exclude nohup.out "$brc:/home1/ncbi/July2023/nt/" "$NT_DIR/"

nextflow pull Yixuan39/targetasm -r 0.1.0
for image in quay.io/biocontainers/{hifiasm:0.25.0--h5ca1c30_0,gfatools:0.5.5--h577a1d6_0,blast:2.14.1--pl5321h6f7f691_0,ncbi-fcs-gx:0.5.5--h9948957_0,metamdbg:1.2--h077b44d_0,minimap2:2.28--h577a1d6_4,samtools:1.22.1--h96c455f_0,rasusa:2.2.2--hc1c3326_0,compleasm:0.2.7--pyh7e72e81_1,quast:5.3.0--py313pl5321h5ca1c30_2} ubuntu:22.04; do
    file="$PROJECT_DATA/images/${image//[\/:]/-}.img"  # Nextflow's cache file name
    [[ -s "$file" ]] || apptainer pull "$file" "docker://$image"
done
