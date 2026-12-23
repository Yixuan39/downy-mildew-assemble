# Plot mitochondrial genome synteny and gene organization across 14 oomycete records (Figure 6).
library(tidyverse)
library(gggenomes)
library(ggnewscale)
library(ggrepel)
library(here)

focal <- c("Pseudoperonospora_humuli_OR502AA", "Pseudoperonospora_cubensis_SC1982", "Pseudoperonospora_cubensis_MSU1")

seqs  <- read_seqs(Sys.glob(here("data/mt_linkage/split/*.fna")))
links <- read_blast(Sys.glob(here("data/mt_linkage/blast/*.tsv"))) |> filter(pident >= 60, length >= 300)
feats <- read_feats(Sys.glob(here("data/mt_linkage/split/*.gb"))) |>
  filter(!type %in% c("gene", "region")) |>
  mutate(
    seq_id = seqs$seq_id[match(file_id, seqs$file_id)],
    feat   = if_else(type == "CDS" & product == "rps10", "rps10", type),
    label  = if_else(
      type == "CDS" & (product == "rps10" | grepl("^ymf", product) | (grepl("^Pseudoperonospora_", seq_id) & grepl("^orf", product))),
      product, NA_character_
    )
  )

y_labels <- as.expression(map2(rev(seqs$seq_id), rev(seqs$length), function(id, len) {
  p   <- strsplit(id, "_")[[1]]
  sp  <- paste(p[1:2], collapse = " ")
  acc <- paste0(sub("^MSU1$", "MSU-1", paste(p[-(1:2)], collapse = "_")), " (", format(len, big.mark = ",", trim = TRUE), " bp)")
  if (id %in% focal) bquote(bolditalic(.(sp)) ~ bold(.(acc))) else bquote(italic(.(sp)) ~ .(acc))
}))

p <- gggenomes(genes = filter(feats, type != "repeat_region"),
               feats = filter(feats, type == "repeat_region"),
               seqs = seqs, links = links) +
  geom_link(aes(fill = pident), color = NA, alpha = 0.55, offset = 0.10) +
  scale_fill_distiller(name = "Pairwise identity (%)", direction = 1, limits = c(60, 100),
                       guide = guide_colorbar(order = 3, alpha = 0.55, barwidth = unit(28, "mm"), barheight = unit(2.2, "mm"),
                                              title.position = "left", title.vjust = 0.85)) +
  new_scale_fill() +
  geom_feat(aes(color = "repeat region"), data = feats(), position = "identity", linewidth = 2.6) +
  scale_color_grey(name = NULL, start = 0.78, end = 0.78, guide = guide_legend(order = 2)) +
  geom_seq(linewidth = 0.3, color = "grey25") +
  geom_gene(aes(fill = feat), size = 1.25, stroke = 0.08,
            intron_aes = aes(colour = NA), rna_aes = aes(fill = fill, colour = colour)) +
  scale_fill_discrete(name = NULL, guide = guide_legend(order = 1, nrow = 1)) +
  geom_text_repel(
    aes(x = (x + xend) / 2, y = y + 0.06, label = label, fontface = if_else(label == "rps10", "bold", "plain")),
    data = genes(!is.na(label)), inherit.aes = FALSE, direction = "x", nudge_y = 0.19,
    min.segment.length = 0, segment.size = 0.22, segment.color = "grey20", box.padding = 0.06,
    point.padding = 0, max.overlaps = Inf, seed = 42, family = "Helvetica", size = 5.2 / .pt
  ) +
  scale_y_continuous(breaks = seq_len(nrow(seqs)), labels = y_labels, expand = expansion(add = c(0.45, 0.55))) +
  theme(text = element_text(family = "Helvetica", size = 6),
        axis.text.x = element_text(size = 5.8, color = "black"),
        axis.text.y = element_text(size = 6, color = "black", hjust = 1),
        legend.position = "bottom", legend.box = "horizontal",
        legend.margin = margin(0, 0, 0, 0), legend.key.height = unit(2.2, "mm"), legend.key.width = unit(3.4, "mm"))

ggsave(here("figures/Figure_6.pdf"), p, width = 180, height = 175, units = "mm", family = "Helvetica", useDingbats = FALSE)
ggsave(here("figures/Figure_6.png"), p, device = ragg::agg_png, width = 180, height = 175, units = "mm", dpi = 600)
