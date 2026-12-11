library(dplyr)
library(tibble)
library(jsonlite)
library(stringr)

setwd("C:/Users/P70095226/Downloads")

# ---- Load JSON (strip BOM) ----
txt <- readLines(file("dev_biology.json", encoding = "UTF-8-BOM"), warn = FALSE)
df  <- fromJSON(paste(txt, collapse = "\n")) %>% as_tibble()

# ---- Edges: one row per unordered pair (collapses A-B / B-A duplicates) ----
edges <- df %>%
  transmute(
    source      = str_trim(source_name),
    target      = str_trim(target_name),
    interaction = type,
    score       = score
  ) %>%
  filter(!is.na(source), !is.na(target)) %>%
  mutate(a = pmin(source, target), b = pmax(source, target)) %>%
  group_by(a, b) %>%
  summarise(
    interaction = paste(unique(interaction), collapse = "; "),
    score       = max(score, na.rm = TRUE),
    .groups     = "drop"
  ) %>%
  rename(source = a, target = b)

# ---- SIF ----
write.table(edges %>% select(source, interaction, target),
            "network.sif", sep = "\t",
            row.names = FALSE, col.names = FALSE, quote = FALSE)

# ---- Edge attributes (score) ----
write.table(
  edges %>% transmute(edge = paste0(source, " (", interaction, ") ", target), score),
  "edge_attributes.tsv", sep = "\t", row.names = FALSE, quote = FALSE)

# ---- Node attributes ----
nodes <- tibble(node = unique(c(edges$source, edges$target)),
                category = "Protein")
write.table(nodes, "node_attributes.tsv", sep = "\t",
            row.names = FALSE, quote = FALSE)