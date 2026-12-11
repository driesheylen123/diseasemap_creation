# ============================================================
# TSPO-PET brain overlay — STAGE 2 DEMO
# Simulated regional BPnd data for two groups:
#   - Cognitive impairment (COG_complaints_group = 1)
#   - No cognitive impairment (COG_complaints_group = 0)
#
# Produces ONE combined, publication-style figure:
#   Row A: No cognitive impairment   (lateral | medial)
#   Row B: Cognitive impairment      (lateral | medial)
#   Row C: Difference (B - A)        (lateral | medial)
#
# This shows how the Stage 1 template extends once you have real
# regional data: same atlas/plotting machinery, just region-level
# values instead of one uniform global value, now split by group
# with a difference row folded into the same figure.
#
# Requires: install.packages(c("patchwork", "cowplot"))
# ============================================================

library(ggseg)
library(dplyr)
library(tidyr)
library(stringr)
library(ggplot2)
library(patchwork)
library(cowplot)

set.seed(42)  # reproducible fake data

# ---- 1. Build atlas region list (same as Stage 1) -----------------------
dk_atlas <- dk()

exclude_labels <- c("lh_corpuscallosum", "rh_corpuscallosum",
                    "lh_unknown", "rh_unknown")

dk_regions <- as_tibble(dk_atlas$data$geom) %>%
  filter(!is.na(label)) %>%
  filter(!label %in% exclude_labels) %>%
  mutate(
    hemi   = str_extract(label, "^(lh|rh)"),
    hemi   = recode(hemi, lh = "left", rh = "right"),
    region = str_remove(label, "^(lh|rh)_")
  )

n_regions <- nrow(dk_regions)  # 68

# ---- 2. SIMULATED regional data for two groups ---------------------------
limbic_frontal_temporal <- c("superiorfrontal", "rostralmiddlefrontal",
                             "parsopercularis", "parstriangularis",
                             "superiortemporal", "middletemporal",
                             "inferiortemporal", "entorhinal",
                             "parahippocampal", "insula",
                             "posteriorcingulate", "isthmuscingulate")

sim_group_data <- dk_regions %>%
  select(label, hemi, region) %>%
  mutate(
    base_value = round(rnorm(n_regions, mean = 1.15, sd = 0.05), 3),
    effect     = ifelse(region %in% limbic_frontal_temporal,
                        rnorm(n_regions, mean = 0.18, sd = 0.04),
                        rnorm(n_regions, mean = 0.04, sd = 0.03)),
    value_noimp = base_value,
    value_imp   = base_value + pmax(effect, 0)
  ) %>%
  select(label, hemi, region, value_noimp, value_imp) %>%
  pivot_longer(cols = c(value_noimp, value_imp),
               names_to = "group", values_to = "value") %>%
  mutate(group = recode(group,
                        value_noimp = "No cognitive impairment",
                        value_imp   = "Cognitive impairment"))

diff_data <- sim_group_data %>%
  select(label, hemi, region, group, value) %>%
  pivot_wider(names_from = group, values_from = value) %>%
  mutate(diff = `Cognitive impairment` - `No cognitive impairment`)

# ---- 3. Unnest polygon coordinates once, join both value sets ------------
# Rename the polygon geometry's own group/subgroup (piece identifiers) up
# front so they never collide with our cohort `group` column.
geom_long <- dk_regions %>%
  select(label, geometry) %>%
  unnest(geometry) %>%
  rename(poly_group = group, poly_subgroup = subgroup)

plot_data <- geom_long %>%
  left_join(sim_group_data, by = "label")

diff_plot_data <- geom_long %>%
  left_join(diff_data %>% select(label, hemi, diff), by = "label")

# ---- 4. Shared plotting helpers ------------------------------------------
shared_limits <- range(sim_group_data$value, na.rm = TRUE)
diff_limit    <- max(abs(diff_data$diff), na.rm = TRUE)

base_brain_theme <- theme_void(base_family = "sans") +
  theme(
    plot.title   = element_text(hjust = 0.5, size = 10, margin = margin(b = 2)),
    legend.title = element_text(size = 9, face = "bold"),
    legend.text  = element_text(size = 8),
    plot.margin  = margin(1, 1, 1, 1)
  )

# Pulls the two hemispheres closer together within a single view panel
# (reduces whitespace BETWEEN the two lateral or two medial hemispheres),
# by translating each hemisphere's polygon as a whole toward the panel's
# midpoint — shapes themselves are not distorted, just shifted.
# squeeze = 1 -> no change; squeeze = 0 -> hemispheres fully overlap.
compress_hemi_x <- function(d, squeeze = 0.55) {
  d %>%
    group_by(hemi) %>%
    mutate(cx = mean(range(x))) %>%
    ungroup() %>%
    mutate(overall_mid = mean(range(x))) %>%
    mutate(x = x + (overall_mid - cx) * (1 - squeeze)) %>%
    select(-cx, -overall_mid)
}

make_view_plot <- function(data, view_name, fill_scale, show_title = TRUE,
                           squeeze = 0.55) {
  d <- data %>% filter(view == view_name) %>% compress_hemi_x(squeeze = squeeze)
  p <- ggplot(d, aes(x = x, y = y,
                     group = interaction(label, poly_group, poly_subgroup))) +
    geom_polygon(aes(fill = .data[[fill_scale$var]]),
                 colour = "grey15", linewidth = 0.12) +
    coord_fixed(expand = FALSE) +
    scale_x_continuous(expand = expansion(mult = 0.02)) +
    scale_y_continuous(expand = expansion(mult = 0.02)) +
    fill_scale$scale +
    base_brain_theme +
    theme(legend.position = "none")
  if (show_title) p <- p + labs(title = str_to_title(view_name))
  p
}

value_scale <- list(
  var = "value",
  scale = scale_fill_viridis_c(name = "BPnd", option = "magma",
                               limits = shared_limits)
)
diff_scale <- list(
  var = "diff",
  scale = scale_fill_gradient2(name = "\u0394 BPnd", low = "#2166AC",
                               mid = "grey95", high = "#B2182B",
                               midpoint = 0, limits = c(-diff_limit, diff_limit))
)

# Row tag (just "A" / "B" / "C", placed at the start of each row)
row_tag <- function(letter) {
  ggplot() + theme_void() +
    coord_cartesian(xlim = c(-1, 1), ylim = c(-1, 1)) +
    annotate("text", x = 0, y = 0, label = letter,
             fontface = "bold", size = 6, hjust = 0.5, family = "sans")
}

# Extracts a standalone legend from a plot, for placing once per row
extract_legend <- function(plot_with_legend) {
  patchwork::wrap_elements(cowplot::get_legend(plot_with_legend))
}

# ---- 5. Build each row: tag | lateral | medial | legend -------------------
build_row <- function(tag_letter, data, fill_scale, is_top_row = FALSE) {
  gdata <- data %>% filter(view %in% c("lateral", "medial"))
  p_lat <- make_view_plot(gdata, "lateral", fill_scale, show_title = is_top_row)
  p_med <- make_view_plot(gdata, "medial",  fill_scale, show_title = is_top_row)
  
  # build one throwaway plot WITH legend, just to extract it cleanly
  legend_src <- make_view_plot(gdata, "lateral", fill_scale, show_title = FALSE) +
    theme(legend.position = "right")
  leg <- extract_legend(legend_src)
  
  (row_tag(tag_letter) | p_lat | plot_spacer() | p_med | leg) +
    plot_layout(widths = c(0.035, 1, 0.12, 1, 0.16))
}

row_A <- build_row("A",
                   plot_data %>% filter(group == "No cognitive impairment"),
                   value_scale, is_top_row = TRUE)
row_B <- build_row("B",
                   plot_data %>% filter(group == "Cognitive impairment"),
                   value_scale, is_top_row = FALSE)
row_C <- build_row("C", diff_plot_data,
                   diff_scale, is_top_row = FALSE)

# ---- 6. Assemble final combined figure ------------------------------------
p_final <- (row_A / row_B / row_C) +
  plot_layout(heights = c(0.4, 0.4, 0.4)) +
  plot_annotation(
    title = "TSPO-PET regional binding by cognitive complaint group",
    subtitle = "Simulated data for illustration \u2014 not real subject values",
    caption = "A: no cognitive impairment  |  B: cognitive impairment  |  C: group difference (B \u2212 A), DK atlas (68 regions)",
    theme = theme(
      plot.title    = element_text(face = "bold", size = 16, hjust = 0),
      plot.subtitle = element_text(size = 10.5, color = "grey35",
                                   face = "italic", hjust = 0,
                                   margin = margin(b = 8)),
      plot.caption  = element_text(size = 18.5, color = "grey45", hjust = 0,
                                   margin = margin(t = 10)),
      plot.margin   = margin(t = 2, r = 2, b = 2, l = 2)
    )
  )

print(p_final)

# ---- 7. Export as SVG, sized to fit the 3-row combined layout -------------
# Requires: install.packages("svglite")
ggsave(
  filename = "pet_brain_group_comparison.svg",
  plot     = p_final,
  device   = "svg",
  width    = 12,    # inches — larger canvas so each brain panel renders bigger
  height   = 12,    # inches — matches wider panels, keeps rows well-proportioned
  units    = "in"
)

# ============================================================
# HOW THIS EXTENDS TO REAL DATA LATER:
# Replace the entire "SIMULATED regional data" block (section 2)
# with something like:
#
#   real_data <- read.csv("regional_bpnd_by_group.csv")
#     # expected columns: label, hemi, region, group, value
#   sim_group_data <- real_data
#
# Everything from section 3 onward (unnest, join, difference calc,
# plotting) runs unchanged, producing the same combined A/B/C figure.
# ============================================================