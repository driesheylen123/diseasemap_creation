library(dplyr)
library(tibble)
library(jsonlite)
library(stringr)

`%||%` <- function(x, y) if (is.null(x) || length(x) == 0) y else x

args <- commandArgs(trailingOnly = TRUE)
input_json <- if (length(args) >= 1) args[[1]] else "programmed_celldeath.json"
output_sif <- if (length(args) >= 2) args[[2]] else "network.sif"
output_stem <- tools::file_path_sans_ext(output_sif)

# ---- Load JSON (strip BOM) ----
txt <- readLines(file(input_json, encoding = "UTF-8-BOM"), warn = FALSE)
records <- fromJSON(paste(txt, collapse = "\n"), simplifyVector = FALSE)

df <- bind_rows(lapply(records, function(record) {
  tibble(
    source_name = as.character(record$source %||% NA_character_),
    target_name = as.character(record$target %||% NA_character_),
    type        = as.character(record$relationship %||% NA_character_),
    score       = as.numeric(record$rel_properties$score %||% NA_real_)
  )
}))

# ---- Edges: one row per unordered pair (collapses A-B / B-A duplicates) ----
edges <- df %>%
  transmute(
    source      = str_trim(source_name),
    target      = str_trim(target_name),
    interaction = str_trim(type),
    score       = score
  ) %>%
  filter(!is.na(source), !is.na(target), source != "", target != "") %>%
  mutate(a = pmin(source, target), b = pmax(source, target)) %>%
  group_by(a, b) %>%
  summarise(
    interaction = paste(unique(na.omit(interaction)), collapse = "; "),
    score       = if (all(is.na(score))) NA_real_ else max(score, na.rm = TRUE),
    .groups     = "drop"
  ) %>%
  rename(source = a, target = b)

# ---- SIF ----
write.table(edges %>% select(source, interaction, target),
            output_sif, sep = "\t",
            row.names = FALSE, col.names = FALSE, quote = FALSE)

# ---- Edge attributes (score) ----
write.table(
  edges %>% transmute(edge = paste0(source, " (", interaction, ") ", target), score),
  paste0(output_stem, "_edge_attributes.tsv"),
  sep = "\t", row.names = FALSE, quote = FALSE)

# ---- Node attributes ----
nodes <- tibble(node = unique(c(edges$source, edges$target)),
                category = "Protein")
write.table(nodes, paste0(output_stem, "_node_attributes.tsv"), sep = "\t",
            row.names = FALSE, quote = FALSE)