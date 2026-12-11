library(dplyr)
library(purrr)
library(tibble)
library(jsonlite)
library(stringr)

setwd("C:/Users/P70095226/Downloads")

# ---- Load JSON (strip BOM) ----
txt <- readLines(file("programmed_celldeath.json", encoding = "UTF-8-BOM"), warn = FALSE)
df  <- fromJSON(paste(txt, collapse = "\n"), flatten = TRUE) %>% as_tibble()

# ---- Edges: one row per unordered pair (collapses A-B / B-A duplicates) ----
edges <- df %>%
  transmute(
    source      = str_trim(p1.properties.name),
    target      = str_trim(p2.properties.name),
    interaction = r.type,
    score       = r.properties.score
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

# ---- Node attributes (category from Neo4j labels) ----
nodes <- bind_rows(
  df %>% transmute(node = str_trim(p1.properties.name), category = map_chr(p1.labels, 1)),
  df %>% transmute(node = str_trim(p2.properties.name), category = map_chr(p2.labels, 1))
) %>%
  distinct() %>%
  filter(node %in% c(edges$source, edges$target))

write.table(nodes, "node_attributes.tsv", sep = "\t",
            row.names = FALSE, quote = FALSE)