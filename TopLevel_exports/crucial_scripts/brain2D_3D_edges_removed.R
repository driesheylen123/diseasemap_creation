# ============================================================
# DK Atlas (68 Regions): Bilateral Spatial Network + True 3D Mesh Reference
# ------------------------------------------------------------
# Layout (top-down / axial view, shared by both panels):
#   - vertical axis   = front-back (same for both hemispheres, so homologous
#                       regions sit at the same height)
#   - horizontal axis = distance from the midline, mirrored left/right
#                       (medial regions close to the axis, lateral ones far)
#   - inter-hemispheric edges cross the axis in a single combined panel
#
# Axis directions (which way x, y, z point) are detected from the anatomy,
# so no assumption about the mesh coordinate convention is needed.
#
# v4: edges come from the ENIGMA Toolbox (HCP group-average FC / SC, DK-68).
#   Run export_enigma_conn.py first to create enigma_fc_dk68.csv and
#   enigma_sc_dk68.csv. If the CSVs are missing, the script falls back to the
#   old random placeholder edges.
#
# Edge rule (section 5) - three gates, then a drawing budget:
#   1. Strength:  FC in the top p% of its block (left intra, right intra,
#      inter-hemispheric), so intra edges cannot swamp inter-hemispheric ones.
#   2. Proximity: intra edges must exceed the FC expected from centroid distance
#      (linear fit across all intra pairs).
#   3. Structure: SC 0 or in the bottom quartile of non-zero SC = "functional only".
#      Only these are drawn by default; homotopic pairs (same region in both
#      hemispheres) and "structurally supported" edges are optional.
#   Budget: strongest first, max N edges per block and max k edges per node,
#   so the figure stays readable.
#   Node size = FC strength (sum of a node's unthresholded FC = weighted degree).
#
# NOT RUN LOCALLY: check the "Orientation detected" message and the
# label-matching message on first run.
# ============================================================

library(dplyr)
library(tidyr)
library(purrr)
library(ggplot2)
library(ggraph)
library(tidygraph)
library(patchwork)

if (!requireNamespace("ggrepel", quietly = TRUE)) install.packages("ggrepel")
library(ggrepel)

# ---- Layout settings ------------------------------------------------------
anterior_at_bottom <- TRUE   # FALSE = front at top
midline_gap        <- 0      # visual spacing on each side of the axis (0 = medial edges touch it)

# ---- Edge settings (ENIGMA) -----------------------------------------------
fc_file         <- "enigma_fc_dk68.csv"
sc_file         <- "enigma_sc_dk68.csv"
top_p_intra        <- 0.10   # gate 1: top 10% FC within each intra-hemispheric block
top_p_inter        <- 0.05   # gate 1: top 5% FC within the inter-hemispheric block
sc_low_quantile    <- 0.25   # gate 3: "functional only" = SC 0 or <= this quantile of non-zero SC
edges_per_hemi     <- 20     # budget: max drawn edges within each hemisphere
edges_inter        <- 20     # budget: max drawn inter-hemispheric edges
max_edges_per_node <- 3      # budget: max drawn edges per node (prevents hub fans)
draw_structural    <- FALSE  # TRUE = also draw "structurally supported" edges
draw_homotopic     <- FALSE  # TRUE = also draw L-X <-> R-X edges (blue)

# ---- 1. Load the 3D atlas -------------------------------------------------
if (!requireNamespace("ggseg3d", quietly = TRUE) || packageVersion("ggseg3d") != "1.6.3") {
  if ("ggseg3d" %in% loadedNamespaces()) unloadNamespace("ggseg3d")
  if (!requireNamespace("remotes", quietly = TRUE)) install.packages("remotes")
  remotes::install_version("ggseg3d", version = "1.6.3", upgrade = "never")
}

library(ggseg3d)
dk_3d <- ggseg3d::dk_3d
dk_3d <- dplyr::as_tibble(as.data.frame(dk_3d))

surf_choice <- "inflated"
nested_col <- intersect(names(dk_3d), c("data", "ggseg_3d"))[1]
if (is.na(nested_col)) {
  nested_col <- names(dk_3d)[sapply(dk_3d, is.list)][1]
}

dk3d_flat <- dk_3d %>%
  filter(surf == surf_choice, hemi %in% c("left", "right")) %>%
  unnest(cols = all_of(nested_col))

mesh_col <- intersect(names(dk3d_flat), c("mesh", "geometry", "ggseg_3d", "data"))[1]

# ---- 2. Extract vertices AND faces per region -----------------------------
# ASSUMPTION: mesh_obj$faces has columns i, j, k, 0-indexed. If your ggseg3d
# version stores faces differently, extract_mesh() is the only place to change.
extract_mesh <- function(mesh_obj) {
  empty <- list(
    verts = tibble(x = numeric(0), y = numeric(0), z = numeric(0)),
    faces = tibble(i = integer(0), j = integer(0), k = integer(0))
  )
  if (is.null(mesh_obj) || is.null(mesh_obj$vertices)) return(empty)
  
  verts <- tibble(
    x = as.numeric(mesh_obj$vertices$x),
    y = as.numeric(mesh_obj$vertices$y),
    z = as.numeric(mesh_obj$vertices$z)
  )
  
  if (is.null(mesh_obj$faces)) {
    return(list(verts = verts, faces = tibble(i = integer(0), j = integer(0), k = integer(0))))
  }
  
  faces <- tibble(
    i = as.integer(mesh_obj$faces$i) + 1L,  # ASSUMPTION: 0-indexed
    j = as.integer(mesh_obj$faces$j) + 1L,
    k = as.integer(mesh_obj$faces$k) + 1L
  )
  list(verts = verts, faces = faces)
}

meta_candidates <- c("label", "region", "hemi", "lobe", mesh_col)
meta_cols <- intersect(names(dk3d_flat), meta_candidates)

region_meta <- dk3d_flat %>%
  select(all_of(meta_cols)) %>%
  rename(mesh_obj = all_of(mesh_col)) %>%
  mutate(row_id = row_number())

mesh_list <- purrr::map(region_meta$mesh_obj, extract_mesh)

# Stitch every region's local mesh into one global vertex/face table,
# offsetting face indices so they still point at the right rows.
verts_all <- vector("list", nrow(region_meta))
faces_all <- vector("list", nrow(region_meta))
vert_offset <- 0L

for (r in seq_len(nrow(region_meta))) {
  v <- mesh_list[[r]]$verts %>%
    mutate(label = region_meta$label[r], hemi = region_meta$hemi[r])
  f <- mesh_list[[r]]$faces %>%
    mutate(
      gi = i + vert_offset, gj = j + vert_offset, gk = k + vert_offset,
      label = region_meta$label[r], hemi = region_meta$hemi[r]
    )
  verts_all[[r]] <- v
  faces_all[[r]] <- f
  vert_offset <- vert_offset + nrow(v)
}

verts_all <- bind_rows(verts_all) %>% mutate(global_vid = row_number())
faces_all <- bind_rows(faces_all) %>% mutate(face_uid = row_number())

if (nrow(verts_all) == 0) stop("Vertex extraction resulted in 0 rows.")

# Mesh decimation: keep 1 in every N faces per region for a fast draft;
# set to 1 for full resolution once you're happy with the layout.
mesh_decimation <- 4
faces_all <- faces_all %>%
  group_by(label, hemi) %>%
  slice(seq(1, n(), by = mesh_decimation)) %>%
  ungroup()

# ---- 3. Top-down projection: 3D -> 2D, one shared mirrored frame ----------
# ggseg3d labels carry a hemisphere prefix ("lh_superiorfrontal"); strip it.
strip_hemi_prefix <- function(x) sub("^(lh_|rh_|left_|right_)", "", tolower(x))

# Anatomical landmarks used to detect which way each mesh axis points.
medial_pat  <- "precuneus|paracentral|isthmuscingulate|posteriorcingulate|cuneus"
lateral_pat <- "middletemporal|supramarginal|parsopercularis|superiortemporal"
front_pat   <- "frontalpole|rostralmiddlefrontal|superiorfrontal|parsorbitalis"
back_pat    <- "lateraloccipital|cuneus|pericalcarine|lingual"
sup_pat     <- "superiorfrontal|superiorparietal|paracentral|precentral|postcentral"
inf_pat     <- "fusiform|inferiortemporal|lingual|entorhinal|parahippocampal|medialorbitofrontal"

project_2d <- function(df) {
  reg <- strip_hemi_prefix(df$label)
  
  # sign of (mean coordinate of group A regions - group B regions); falls back
  # to `default` if either group is missing from the atlas.
  axis_sign <- function(v, pat_a, pat_b, mask, default) {
    d <- sign(mean(v[mask & grepl(pat_a, reg)]) - mean(v[mask & grepl(pat_b, reg)]))
    if (is.na(d) || d == 0) default else d
  }
  
  all_rows <- rep(TRUE, nrow(df))
  
  # Direction of the MEDIAL side along x, per hemisphere (+1 = toward +x)
  med_dir <- c(
    left  = axis_sign(df$x, medial_pat, lateral_pat, df$hemi == "left",  +1),
    right = axis_sign(df$x, medial_pat, lateral_pat, df$hemi == "right", -1)
  )
  ant_sign <- axis_sign(df$y, front_pat, back_pat, all_rows, +1)  # +1 = front at +y
  sup_sign <- axis_sign(df$z, sup_pat,   inf_pat,  all_rows, +1)  # +1 = superior at +z
  
  message(sprintf(
    "Orientation detected: left medial side = %s x, right medial side = %s x, front = %s y, top = %s z",
    ifelse(med_dir["left"]  > 0, "+", "-"),
    ifelse(med_dir["right"] > 0, "+", "-"),
    ifelse(ant_sign > 0, "+", "-"),
    ifelse(sup_sign > 0, "+", "-")
  ))
  
  df %>%
    mutate(
      # distance from this hemisphere's own medial edge
      lat = ifelse(unname(med_dir[hemi]) > 0,
                   ave(x, hemi, FUN = max) - x,
                   x - ave(x, hemi, FUN = min)),
      x2d   = ifelse(hemi == "left", -(midline_gap + lat), midline_gap + lat),
      y2d   = if (anterior_at_bottom) -ant_sign * y else ant_sign * y,
      depth = sup_sign * z          # higher = closer to a viewer looking down
    ) %>%
    select(-lat)
}

verts_all <- project_2d(verts_all)

# 2D centroids for the layout; 3D centroids (mesh coordinates) for distances.
region_centroids_2d <- verts_all %>%
  group_by(label, hemi) %>%
  summarise(
    x2d = mean(x2d), y2d = mean(y2d),
    x3d = mean(x),   y3d = mean(y),   z3d = mean(z),
    .groups = "drop"
  ) %>%
  mutate(name = paste0(hemi, "_", label))

# ---- 4. Lobe grouping for color clarity -----------------------------------
lobe_lookup <- tibble::tribble(
  ~label,                      ~lobe,       ~abbrev, ~full_name,
  "superiorfrontal",           "Frontal",   "SFG",   "superior frontal gyrus",
  "rostralmiddlefrontal",      "Frontal",   "RMFG",  "rostral middle frontal gyrus",
  "caudalmiddlefrontal",       "Frontal",   "CMFG",  "caudal middle frontal gyrus",
  "parsopercularis",           "Frontal",   "POp",   "pars opercularis",
  "parsorbitalis",             "Frontal",   "POr",   "pars orbitalis",
  "parstriangularis",          "Frontal",   "PTr",   "pars triangularis",
  "lateralorbitofrontal",      "Frontal",   "LOFC",  "lateral orbitofrontal cortex",
  "medialorbitofrontal",       "Frontal",   "MOFC",  "medial orbitofrontal cortex",
  "precentral",                "Frontal",   "PrCG",  "precentral gyrus",
  "paracentral",               "Frontal",   "PCL",   "paracentral lobule",
  "frontalpole",               "Frontal",   "FP",    "frontal pole",
  "superiorparietal",          "Parietal",  "SPL",   "superior parietal lobule",
  "inferiorparietal",          "Parietal",  "IPL",   "inferior parietal lobule",
  "supramarginal",             "Parietal",  "SMG",   "supramarginal gyrus",
  "postcentral",               "Parietal",  "PoCG",  "postcentral gyrus",
  "precuneus",                 "Parietal",  "PCUN",  "precuneus",
  "superiortemporal",          "Temporal",  "STG",   "superior temporal gyrus",
  "middletemporal",            "Temporal",  "MTG",   "middle temporal gyrus",
  "inferiortemporal",          "Temporal",  "ITG",   "inferior temporal gyrus",
  "bankssts",                  "Temporal",  "BSTS",  "banks of superior temporal sulcus",
  "fusiform",                  "Temporal",  "FUS",   "fusiform gyrus",
  "transversetemporal",        "Temporal",  "TTG",   "transverse temporal gyrus",
  "entorhinal",                "Temporal",  "ENT",   "entorhinal cortex",
  "temporalpole",              "Temporal",  "TP",    "temporal pole",
  "parahippocampal",           "Temporal",  "PHC",   "parahippocampal gyrus",
  "lateraloccipital",          "Occipital", "LOCC",  "lateral occipital cortex",
  "cuneus",                    "Occipital", "CUN",   "cuneus",
  "pericalcarine",             "Occipital", "PCAL",  "pericalcarine cortex",
  "lingual",                   "Occipital", "LING",  "lingual gyrus",
  "caudalanteriorcingulate",   "Cingulate", "cACC",  "caudal anterior cingulate",
  "rostralanteriorcingulate",  "Cingulate", "rACC",  "rostral anterior cingulate",
  "posteriorcingulate",        "Cingulate", "PCC",   "posterior cingulate cortex",
  "isthmuscingulate",          "Cingulate", "ISTC",  "isthmus cingulate",
  "insula",                    "Insula",    "INS",   "insula",
  "corpuscallosum",            "Other",     "CC",    "corpus callosum"
)

lobe_base_colors <- c(
  Frontal   = "#3B6FB6",
  Parietal  = "#3FA34D",
  Temporal  = "#E08214",
  Occipital = "#8E44AD",
  Cingulate = "#D6362E",
  Insula    = "#7F8C8D",
  Other     = "#BDBDBD"
)

add_lobe <- function(df) {
  df %>%
    mutate(label_clean = tolower(gsub("[^a-zA-Z]", "", strip_hemi_prefix(label)))) %>%
    left_join(lobe_lookup %>% mutate(label_clean = tolower(gsub("[^a-zA-Z]", "", label))) %>%
                select(label_clean, lobe, abbrev, full_name),
              by = "label_clean") %>%
    mutate(
      lobe   = tidyr::replace_na(lobe, "Other"),
      abbrev = dplyr::coalesce(abbrev, toupper(substr(strip_hemi_prefix(label), 1, 4)))
    ) %>%
    select(-label_clean)
}

# `key` matches ENIGMA labels after lower-casing, e.g. "l_middletemporal"
region_centroids_2d <- region_centroids_2d %>% add_lobe() %>%
  mutate(
    label_short = paste0(toupper(substr(hemi, 1, 1)), "-", abbrev),
    key = tolower(paste0(ifelse(hemi == "left", "L", "R"), "_", strip_hemi_prefix(label)))
  )

unmatched <- region_centroids_2d %>% filter(lobe == "Other", !grepl("corpuscallosum|unknown", label))
if (nrow(unmatched) > 0) {
  warning("Regions not found in lobe_lookup, filed under 'Other': ",
          paste(unique(unmatched$label), collapse = ", "),
          " -- add them to lobe_lookup above if this is unexpected.")
}

# Companion abbreviation key
region_abbrev_key <- region_centroids_2d %>%
  distinct(label_short, label = strip_hemi_prefix(label), lobe) %>%
  arrange(lobe, label)
print(region_abbrev_key, n = Inf)
write.csv(region_abbrev_key, "region_abbreviation_key.csv", row.names = FALSE)
cat("Region abbreviation key saved to 'region_abbreviation_key.csv'\n")

# Compact "ABBR = full name" key, grouped by lobe, for an on-figure caption.
abbrev_caption <- lobe_lookup %>%
  filter(label != "corpuscallosum") %>%
  arrange(lobe, label) %>%
  group_by(lobe) %>%
  summarise(txt = paste0(abbrev, "=", full_name, collapse = "  |  "), .groups = "drop") %>%
  mutate(line = paste0(lobe, ":  ", txt)) %>%
  pull(line) %>%
  paste(collapse = "\n")
abbrev_caption <- paste0("Node prefix L-/R- = left/right hemisphere.\n", abbrev_caption)

faces_all <- faces_all %>% add_lobe()

# ---- 5. Network edges: ENIGMA HCP functional connectivity ------------------
# Graph nodes = the cortical regions only (corpus callosum / unknown dropped).
ctx_nodes  <- region_centroids_2d %>% filter(!grepl("corpuscallosum|unknown|medialwall", label))
use_enigma <- file.exists(fc_file) && file.exists(sc_file)

if (use_enigma) {
  
  read_mat <- function(f) {
    m <- as.matrix(read.csv(f, row.names = 1, check.names = FALSE))
    rownames(m) <- tolower(rownames(m))
    colnames(m) <- tolower(colnames(m))
    m
  }
  fc <- read_mat(fc_file)
  sc <- read_mat(sc_file)
  stopifnot(identical(rownames(fc), colnames(fc)), identical(rownames(sc), colnames(sc)))
  
  # Hard check: mesh regions and ENIGMA regions must be the same 68
  miss_in_fc   <- setdiff(ctx_nodes$key, rownames(fc))
  miss_in_mesh <- setdiff(rownames(fc), ctx_nodes$key)
  if (length(miss_in_fc) + length(miss_in_mesh) > 0) {
    stop("Label mismatch between atlas mesh and ENIGMA matrices.\n",
         "In mesh, not in ENIGMA: ", paste(miss_in_fc, collapse = ", "), "\n",
         "In ENIGMA, not in mesh: ", paste(miss_in_mesh, collapse = ", "))
  }
  message(sprintf("Matched %d regions between mesh and ENIGMA matrices.", nrow(ctx_nodes)))
  
  nodes_ctx <- ctx_nodes
  keys <- nodes_ctx$key
  fc <- fc[keys, keys]
  sc <- sc[keys, keys]          # align SC to the same node order
  diag(fc) <- NA
  diag(sc) <- NA
  
  # Node annotation: FC strength = sum of unthresholded FC (weighted degree)
  nodes_ctx$fc_strength <- rowSums(fc, na.rm = TRUE)
  
  # All region pairs (upper triangle); i, j index into nodes_ctx
  ut <- which(upper.tri(fc), arr.ind = TRUE)
  pairs <- tibble(
    i = ut[, 1], j = ut[, 2],
    from = keys[ut[, 1]], to = keys[ut[, 2]],
    weight = fc[ut], sc = sc[ut],
    hemi_i = nodes_ctx$hemi[ut[, 1]], hemi_j = nodes_ctx$hemi[ut[, 2]]
  ) %>%
    mutate(
      block     = case_when(hemi_i == "left"  & hemi_j == "left"  ~ "left",
                            hemi_i == "right" & hemi_j == "right" ~ "right",
                            TRUE ~ "inter"),
      edge_type = ifelse(block == "inter", "inter-hemispheric", "intra-hemispheric"),
      homotopic = block == "inter" &
        sub("^[lr]_", "", from) == sub("^[lr]_", "", to)
    )
  
  # Distance correction (intra-hemispheric pairs only).
  # Inflated-surface coordinates distort distances and the hemispheres may be
  # offset, so no distance term is used for inter-hemispheric pairs.
  xyz <- as.matrix(nodes_ctx[, c("x3d", "y3d", "z3d")])
  pairs$dist <- sqrt(rowSums((xyz[pairs$i, , drop = FALSE] - xyz[pairs$j, , drop = FALSE])^2))
  pairs$dist[pairs$block == "inter"] <- NA_real_
  
  intra_idx <- pairs$block != "inter"
  dist_fit  <- lm(weight ~ dist, data = pairs[intra_idx, ])
  pairs$dist_resid <- NA_real_
  pairs$dist_resid[intra_idx] <-
    pairs$weight[intra_idx] - predict(dist_fit, newdata = pairs[intra_idx, ])
  
  # SC cutoff for "functional only": 0, or <= bottom quartile of non-zero SC
  sc_up  <- pairs$sc[!is.na(pairs$sc)]
  sc_cut <- unname(quantile(sc_up[sc_up > 0], sc_low_quantile))
  
  # Gate 1 (strength): top-p FC within each block, homotopic pairs excluded.
  # Gate 2 (proximity): intra edges must exceed the distance-expected FC.
  # Gate 3 (structure): SC 0 / bottom quartile of non-zero SC = "functional only".
  top_p <- c(left = top_p_intra, right = top_p_intra, inter = top_p_inter)
  
  edges_cand <- pairs %>%
    filter(weight > 0, !homotopic) %>%
    group_by(block) %>%
    filter(weight >= quantile(weight, 1 - top_p[[first(block)]])) %>%
    ungroup() %>%
    filter(block == "inter" | dist_resid > 0) %>%
    mutate(edge_class = ifelse(sc <= sc_cut, "functional only", "structurally supported"))
  
  homo_edges <- pairs %>%
    filter(homotopic, weight > 0) %>%
    mutate(edge_class = "homotopic")
  
  message("Edges passing gates 1-3, per class and block:")
  print(table(edges_cand$edge_class, edges_cand$block))
  message(sprintf("Homotopic pairs with FC > 0: %d (drawn: %s)", nrow(homo_edges), draw_homotopic))
  
  # Drawing budget: strongest first, per-block cap, per-node degree cap
  drawn_classes <- c("functional only", if (draw_structural) "structurally supported")
  pool <- edges_cand %>%
    filter(edge_class %in% drawn_classes) %>%
    arrange(desc(weight))
  
  budget <- c(left = edges_per_hemi, right = edges_per_hemi, inter = edges_inter)
  used   <- c(left = 0L, right = 0L, inter = 0L)
  deg    <- integer(nrow(nodes_ctx))
  keep   <- logical(nrow(pool))
  for (e in seq_len(nrow(pool))) {
    blk <- pool$block[e]; a <- pool$i[e]; z <- pool$j[e]
    if (used[[blk]] < budget[[blk]] && deg[a] < max_edges_per_node && deg[z] < max_edges_per_node) {
      keep[e]     <- TRUE
      used[[blk]] <- used[[blk]] + 1L
      deg[a]      <- deg[a] + 1L
      deg[z]      <- deg[z] + 1L
    }
  }
  edges_sel <- pool[keep, ]
  if (draw_homotopic) edges_sel <- bind_rows(edges_sel, homo_edges)
  
  edges_clean <- edges_sel %>%
    transmute(from = i, to = j, weight, edge_type, edge_class)
  
  message(sprintf("Edges drawn: %d", nrow(edges_clean)))
  print(table(edges_clean$edge_class, edges_clean$edge_type))
  
  homo_txt   <- ifelse(draw_homotopic, "drawn (blue)", "not drawn")
  struct_txt <- ifelse(draw_structural, "also drawn", "not drawn")
  method_note <- sprintf(
    paste0("Edges: HCP group-average FC (ENIGMA Toolbox, DK-68). Gates: FC in top %d%% of intra-hemispheric blocks / top %d%% inter-hemispheric; ",
           "intra edges above distance-expected FC; 'functional only' = SC 0 or <= %.2f (bottom quartile of non-zero SC).\n",
           "Budget: max %d edges per hemisphere, %d inter-hemispheric, %d per node. Homotopic pairs %s (n = %d with FC > 0); ",
           "structurally supported edges %s. Node size = FC strength (sum of FC)."),
    round(top_p_intra * 100), round(top_p_inter * 100), sc_cut,
    edges_per_hemi, edges_inter, max_edges_per_node,
    homo_txt, nrow(homo_edges), struct_txt
  )
  
} else {
  
  warning("ENIGMA CSVs not found (", fc_file, ", ", sc_file, "): using RANDOM placeholder edges.")
  
  nodes_ctx   <- ctx_nodes %>% mutate(fc_strength = 1)
  node_names  <- nodes_ctx$name
  left_nodes  <- nodes_ctx$name[nodes_ctx$hemi == "left"]
  right_nodes <- nodes_ctx$name[nodes_ctx$hemi == "right"]
  
  set.seed(42)
  n_intra <- 80
  n_inter <- 40
  
  intra_edges <- bind_rows(
    data.frame(from = sample(left_nodes,  n_intra / 2, replace = TRUE),
               to   = sample(left_nodes,  n_intra / 2, replace = TRUE)),
    data.frame(from = sample(right_nodes, n_intra / 2, replace = TRUE),
               to   = sample(right_nodes, n_intra / 2, replace = TRUE))
  ) %>% mutate(edge_type = "intra-hemispheric")
  
  inter_edges <- data.frame(
    from = sample(left_nodes,  n_inter, replace = TRUE),
    to   = sample(right_nodes, n_inter, replace = TRUE)
  ) %>% mutate(edge_type = "inter-hemispheric")
  
  edges_df <- bind_rows(intra_edges, inter_edges) %>%
    mutate(weight = runif(n(), 0.1, 1.0)) %>%
    filter(from != to) %>%
    distinct(from, to, .keep_all = TRUE)
  
  weight_threshold <- quantile(edges_df$weight[edges_df$edge_type == "intra-hemispheric"], 0.65)
  edges_clean <- edges_df %>%
    filter(edge_type == "inter-hemispheric" | weight >= weight_threshold) %>%
    mutate(from_id = match(from, node_names), to_id = match(to, node_names),
           edge_class = "placeholder (random)") %>%
    filter(!is.na(from_id) & !is.na(to_id)) %>%
    select(from = from_id, to = to_id, weight, edge_type, edge_class)
  
  method_note <- "PLACEHOLDER: random edges (ENIGMA CSVs not found). Not real connectivity."
}

# Draw weak edges first so the strongest end up on top
edges_clean <- edges_clean %>% arrange(weight)

edge_class_colors <- c(
  "functional only"        = "#D6362E",
  "structurally supported" = "grey50",
  "homotopic"              = "#2C7FB8",
  "placeholder (random)"   = "grey70"
)
edge_class_linetypes <- c(
  "functional only"        = "solid",
  "structurally supported" = "dashed",
  "homotopic"              = "solid",
  "placeholder (random)"   = "solid"
)

# ---- 6. Panel A: NODES + EDGES, single combined bilateral panel ------------
g <- tbl_graph(nodes = nodes_ctx, edges = edges_clean, directed = FALSE)

p_network <- ggraph(g, layout = 'manual', x = nodes_ctx$x2d, y = nodes_ctx$y2d) +
  geom_vline(xintercept = 0, linetype = "dashed", color = "grey75", linewidth = 0.4) +
  geom_edge_arc(
    aes(edge_width = weight, edge_alpha = weight, edge_colour = edge_class),
    strength = 0.15, show.legend = FALSE
  ) +
  scale_edge_width(range = c(0.3, 1.5), guide = "none") +
  scale_edge_alpha(range = c(0, 0), guide = "none") +          # invisible, still counts for plot limits
  scale_edge_colour_manual(values = edge_class_colors, guide = "none") +
  geom_node_point(aes(fill = lobe, size = fc_strength), shape = 21, color = "black", stroke = 0.4) +
  scale_size_continuous(range = c(2, 6), name = "Node FC strength") +
  geom_node_text(aes(label = label_short), size = 2.1, repel = TRUE, max.overlaps = 100, color = "grey20") +
  scale_fill_manual(values = lobe_base_colors, name = "Anatomical Lobe",
                    guide = guide_legend(override.aes = list(size = 4))) +
  coord_fixed(clip = "off") +
  theme_void() +
  theme(
    plot.background = element_rect(fill = "#F9F9F9", color = NA),
    panel.background = element_rect(fill = "#F9F9F9", color = NA),
    plot.title = element_text(face = "bold", size = 12, hjust = 0.5),
    legend.position = "right"
  ) +
  labs(title = "Bilateral Functional Network (Top-Down, Left | Right)")

# ---- 7. Panel B: TRUE mesh (triangulated faces), same mirrored frame -------
tri_long <- faces_all %>%
  pivot_longer(cols = c(gi, gj, gk), names_to = "vertex_role", values_to = "global_vid") %>%
  left_join(verts_all %>% select(global_vid, x2d, y2d, depth), by = "global_vid")

# Painter's algorithm: seen from above, ventral/medial faces lie beneath the
# dorsal ones, so draw the highest triangles last.
face_order <- tri_long %>%
  group_by(face_uid) %>%
  summarise(face_depth = mean(depth), .groups = "drop") %>%
  mutate(draw_id = rank(face_depth, ties.method = "first"))

tri_long <- tri_long %>%
  left_join(face_order %>% select(face_uid, draw_id), by = "face_uid") %>%
  arrange(draw_id)

p_reference <- ggplot(tri_long, aes(x2d, y2d, group = draw_id, fill = lobe)) +
  geom_polygon(colour = "grey55", linewidth = 0.04, alpha = 0.95) +
  geom_vline(xintercept = 0, linetype = "dashed", color = "grey60", linewidth = 0.4) +
  geom_text_repel(
    data = region_centroids_2d, aes(x = x2d, y = y2d, label = label_short),
    inherit.aes = FALSE, size = 2.1, color = "black", fontface = "bold",
    max.overlaps = 100, segment.size = 0.2
  ) +
  scale_fill_manual(values = lobe_base_colors, guide = "none") + # shares legend with panel A
  coord_fixed() +
  theme_void() +
  theme(
    plot.background = element_rect(fill = "#F9F9F9", color = NA),
    panel.background = element_rect(fill = "#F9F9F9", color = NA),
    plot.title = element_text(face = "bold", size = 12, hjust = 0.5)
  ) +
  labs(title = "3D Anatomical Reference (Top-Down, True Mesh, Labeled)")

# ---- 8. Combine and save ---------------------------------------------------
method_note <- "Node size = FC strength (sum of HCP group-average FC, ENIGMA Toolbox, DK-68). No edges shown.\n "
combined_bilateral_plot <- (p_network | p_reference) +
  plot_layout(guides = "collect") +
  plot_annotation(
    caption = paste0(method_note, "\n\n", abbrev_caption),
    theme = theme(plot.caption = element_text(size = 6.5, hjust = 0, lineheight = 1.2, color = "grey25"))
  )

print(combined_bilateral_plot)
ggsave("bilateral_networks_v4_no_edges.png", combined_bilateral_plot, width = 15, height = 9, dpi = 300)
cat("Successfully generated and saved 'bilateral_networks_v4_enigma_fc.png'!\n")