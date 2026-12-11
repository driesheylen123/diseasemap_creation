# Set working directory (if the folder exists)
setwd("C:/Users/P70095226/Documents/COVID_map")

# Load required package
library(dplyr)

#

# Import the csv file
df1 <- read.csv(
  "reactome_pathway_summary_extended.csv",
  header = TRUE,
  stringsAsFactors = FALSE, sep = ";"
)

# Import the csv file
df2 <- read.csv(
  "reactome_mapped_proteins_coverage.csv",
  header = TRUE,
  stringsAsFactors = FALSE, sep = ","
)




# df1 = pathway table (per pathway)
# df2 = mapping table (ProteinID, PathwayID)

# Example df2 format:
# ProteinID    Pathway.ID
# P12345       R-HSA-194313
# P67890       R-HSA-194313
# Q11111       R-HSA-5638303

# Join
library(dplyr)
df1 <- df1 %>% rename(Pathway.ID = Pathway.ID..3368.5948.proteins.get.mapped.in.reactome.)

df_expanded <- df2 %>%
  left_join(df1, by = c("Pathway.ID" = "Pathway.ID"))

# Now df_expanded has columns:
# ProteinID | Pathway.ID | Pathway.Name | Entities.Found | Total.Entities | Coverage | TopLevelPathways

num_unique_proteins <- n_distinct(df_expanded$UniProt.ID)

df_pc_death <- df_expanded %>%
  filter(grepl("programmed cell death", TopLevelPathways, ignore.case = TRUE))

num_unique_proteins <- n_distinct(df_pc_death$UniProt.ID)


library(dplyr)

df_summary <- df_expanded %>%
  # keep only valid toplevel pathways
  filter(!is.na(TopLevelPathways),
         TopLevelPathways != "",
         !grepl("not found", TopLevelPathways, ignore.case = TRUE)) %>%
  # group and count unique proteins
  group_by(TopLevelPathways) %>%
  summarise(num_unique_proteins = n_distinct(UniProt.ID), .groups = "drop") %>%
  arrange(desc(num_unique_proteins))

# View result
print(df_summary)



library(dplyr)

# Assume df_expanded is your final dataframe after the join
# It should contain: ProteinID, Pathway.ID, TopLevelPathways

# Create an output folder (optional, so files don’t clutter)
dir.create("TopLevel_exports", showWarnings = FALSE)

# Split by TopLevelPathways
df_expanded %>%
  group_split(TopLevelPathways) %>%
  purrr::walk(~ {
    category <- unique(.x$TopLevelPathways)
    filename <- paste0("TopLevel_exports/", gsub(" ", "_", category), ".csv")
    
    write.csv(
      .x %>% select(UniProt.ID, Pathway.ID, TopLevelPathways),
      filename,
      row.names = FALSE
    )
  })


############## Evaluating the overlap in protein ID's across the toplevels ############
library(dplyr)
library(tidyr)
library(purrr)

# Filter valid pathways
df_clean <- df_expanded %>%
  filter(!is.na(TopLevelPathways),
         TopLevelPathways != "",
         !grepl("not found", TopLevelPathways, ignore.case = TRUE))

# Make list of UniProt.ID sets per pathway
sets <- df_clean %>%
  group_by(TopLevelPathways) %>%
  summarise(IDs = list(unique(UniProt.ID)), .groups = "drop")

# Generate all pairwise combinations of pathways
pairwise_overlap <- expand.grid(
  PathwayA = sets$TopLevelPathways,
  PathwayB = sets$TopLevelPathways,
  stringsAsFactors = FALSE
) %>%
  filter(PathwayA < PathwayB) %>%  # avoid duplicates and self-pairs
  rowwise() %>%
  mutate(
    overlap = length(intersect(
      sets$IDs[[which(sets$TopLevelPathways == PathwayA)]],
      sets$IDs[[which(sets$TopLevelPathways == PathwayB)]]
    )),
    union_size = length(union(
      sets$IDs[[which(sets$TopLevelPathways == PathwayA)]],
      sets$IDs[[which(sets$TopLevelPathways == PathwayB)]]
    )),
    jaccard = overlap / union_size
  ) %>%
  ungroup() %>%
  arrange(desc(overlap))

# View top overlaps
print(pairwise_overlap)

