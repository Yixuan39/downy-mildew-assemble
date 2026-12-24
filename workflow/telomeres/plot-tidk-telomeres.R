# Plot tidk telomere-repeat density across the 20 longest nuclear contigs per focal isolate (Figure S1).
library(tidyverse)
library(here)
library(patchwork)

in_root <- here("data", "tidk_telomeres")

isolates <- tribble(
  ~id,                                 ~species,      ~strain,
  "Pseudoperonospora_cubensis_MSU1",   "P. cubensis", "(MSU-1)",
  "Pseudoperonospora_cubensis_SC1982", "P. cubensis", "(SC1982)",
  "Pseudoperonospora_humuli_OR502AA",  "P. humuli",   "(OR502AA)"
)

plot_isolate <- function(id, species, strain, idx) {
  top20 <- read_tsv(file.path(in_root, id, "lengths.tsv"), col_names = c("id", "length_bp"), show_col_types = FALSE) |>
    arrange(desc(length_bp), id) |>
    slice_head(n = 20) |>
    mutate(length_Mb = length_bp / 1e6, panel = fct_inorder(sprintf("%s (%.2f Mb)", id, length_Mb)))
  windows <- read_tsv(file.path(in_root, id, paste0(id, ".TTTAGGG_telomeric_repeat_windows.tsv")), show_col_types = FALSE) |>
    inner_join(select(top20, id, panel), by = "id") |>
    arrange(id, window) |>
    mutate(.by = id, position_Mb = (lag(window, default = 0) + window) / 2e6,
           count = forward_repeat_number + reverse_repeat_number) |>
    filter(count > 0) |>
    arrange(count)
  x_max <- ceiling(max(top20$length_Mb) * 2) / 2

  ggplot(windows, aes(position_Mb, count)) +
    geom_segment(data = top20, aes(x = 0, xend = length_Mb, y = 0, yend = 0), inherit.aes = FALSE, color = "grey65", linewidth = 0.4) +
    geom_segment(data = top20, aes(x = length_Mb, xend = length_Mb, y = 0, yend = 68), inherit.aes = FALSE, color = "grey70", linewidth = 0.35, linetype = "dashed") +
    geom_col(width = 0.007 * x_max, position = "identity", fill = "#0072B2", color = NA) +
    facet_wrap(~panel, ncol = 1) +
    scale_x_continuous(limits = c(-0.05, x_max + 0.05), breaks = 0:floor(x_max), expand = expansion(mult = c(0.01, 0.02))) +
    scale_y_continuous(limits = c(0, 70), breaks = c(0, 30, 60), expand = expansion(mult = c(0, 0.04))) +
    labs(title = bquote(italic(.(species)) ~ .(strain)), x = "Position on contig (Mb)",
         y = if (idx == 1L) "TTTAGGG / CCCTAAA count per 10-kb window" else NULL) +
    theme_bw(base_size = 7, base_family = "Helvetica") +
    theme(plot.title = element_text(size = 9.5, hjust = 0.5, face = "bold"),
          strip.text = element_text(size = 6.5, margin = margin(1, 2, 1, 2)),
          panel.spacing.y = unit(1, "mm"), panel.grid.minor = element_blank(), plot.margin = margin(3, 3, 3, 3))
}

p <- pmap(mutate(isolates, idx = row_number()), plot_isolate) |> wrap_plots(nrow = 1)
ggsave(here("figures", "Figure_S1.pdf"), p, device = grDevices::pdf, width = 8.27, height = 11.2, units = "in", family = "Helvetica", useDingbats = FALSE)
ggsave(here("figures", "Figure_S1.png"), p, device = ragg::agg_png, width = 8.27, height = 11.2, units = "in", dpi = 600)
