# GENESPACE over the genomes staged by stage-genomes.sh.
# Run once to write tmp/, run orthofinder-contigs.sh, then run again to finish synteny.
library(GENESPACE)

wd <- file.path(Sys.getenv("PROJECT_DATA", file.path("/share/callahanlabbio", Sys.getenv("USER"), "downy")), "results/synteny-orthology")
genomes <- sort(list.dirs(file.path(wd, "genomes"), full.names = FALSE, recursive = FALSE))
path2mcscanx <- Sys.getenv("MCSCANX_DIR", dirname(Sys.which("MCScanX")))

if (!dir.exists(file.path(wd, "peptide"))) {
  parse_annotations(
    rawGenomeRepo = file.path(wd, "genomes"),
    genomeDirs = genomes,
    genomeIDs = genomes,
    headerSep = NA,
    headerEntryIndex = 1,
    gffIdColumn = "ID",
    genespaceWd = wd
  )
}
gpar <- init_genespace(wd = wd, nCores = as.integer(Sys.getenv("SLURM_CPUS_PER_TASK", "10")), dotplots = "never", path2mcscanx = path2mcscanx)
run_genespace(gpar)
