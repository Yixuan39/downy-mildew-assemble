# Stage 2 of 3. NetGPI 1.1 GPI-anchor prediction via DTU web server (run on login node).
library(ragp)

project_data <- Sys.getenv("PROJECT_DATA", file.path("/share/callahanlabbio", Sys.getenv("USER"), "downy"))
assemblies <- c("Pseudoperonospora_cubensis_MSU1",
                "Pseudoperonospora_cubensis_SC1982",
                "Pseudoperonospora_humuli_OR502AA",
                "Peronospora_effusa_UA202013_star")

for (asm in assemblies) {
  out <- file.path(project_data, "results/secretome-effectome", asm)
  res <- get_netGPI(data = file.path(out, "signalp_no_mtp_no_tm.faa"))
  write.table(res, file.path(out, "netgpi.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
}
