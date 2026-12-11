#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# protein_hospitalization_zscore.R
#
# Computes, for each protein (Assay) in an Olink long-format NPX file,
# a standardized mean difference (SMD / "z-score-like" value) between
# hospitalized and non-hospitalized samples, restricted to the IMPACO cohort.
#
# VALUE = (mean_NPX_hospitalized - mean_NPX_non_hospitalized) / pooled_SD
#
# Positive value  -> protein higher in hospitalized group
# Negative value  -> protein higher in non-hospitalized group
#
# Usage:
#   Rscript protein_hospitalization_zscore.R
#
# (filenames are hardcoded below -- edit the CONFIG section if they change)
# ---------------------------------------------------------------------------

suppressWarnings(suppressMessages({
  library(dplyr)
  library(readr)
  library(stringr)
}))

# ---- CONFIG: hardcoded filenames ----
metadata_path  <- "Patient_information_sheet_plus.csv"
longdata_path  <- "IMPACO_NPX_long.csv"
output_path    <- "protein_scores.txt"
cohort_prefix  <- "IMPACO"
keep_failed_qc <- FALSE

# ---- Load data ----
meta    <- read_csv(metadata_path, show_col_types = FALSE)
long_df <- read_csv(longdata_path, show_col_types = FALSE)

# ---- Standardize key column names ----
if ("Sample ID" %in% colnames(meta)) {
  meta <- meta %>% rename(SampleID = `Sample ID`)
}

if (!"SampleID" %in% colnames(meta)) {
  stop(sprintf("Could not find a Sample ID column in metadata. Found columns: %s",
               paste(colnames(meta), collapse = ", ")))
}
if (!"SampleID" %in% colnames(long_df)) {
  stop(sprintf("Could not find 'SampleID' column in long-format data. Found columns: %s",
               paste(colnames(long_df), collapse = ", ")))
}
if (!"Hospital_admission" %in% colnames(meta)) {
  stop("Metadata is missing 'Hospital_admission' column.")
}

# ---- Restrict to cohort ----
meta    <- meta    %>% filter(str_starts(as.character(SampleID), cohort_prefix))
long_df <- long_df %>% filter(str_starts(as.character(SampleID), cohort_prefix))

if (nrow(meta) == 0 || nrow(long_df) == 0) {
  stop(sprintf("No rows found for cohort prefix '%s' in one of the input files.", cohort_prefix))
}

# ---- Optional QC filter ----
if (!keep_failed_qc && "QC_Warning" %in% colnames(long_df)) {
  n_before <- nrow(long_df)
  long_df <- long_df %>% filter(QC_Warning == "Pass")
  message(sprintf("Dropped %d rows failing QC (QC_Warning != 'Pass').", n_before - nrow(long_df)))
}

# ---- Merge ----
merged <- long_df %>%
  left_join(meta %>% select(SampleID, Hospital_admission), by = "SampleID")

n_missing <- sum(is.na(merged$Hospital_admission))
if (n_missing > 0) {
  message(sprintf("Warning: %d rows had no matching metadata / Hospital_admission and will be dropped.", n_missing))
}
merged <- merged %>%
  filter(!is.na(Hospital_admission)) %>%
  mutate(Hospital_admission = as.integer(Hospital_admission))

if (!all(c("Assay", "NPX") %in% colnames(merged))) {
  stop(sprintf("Expected 'Assay' and 'NPX' columns in long-format data. Found: %s",
               paste(colnames(merged), collapse = ", ")))
}

# ---- Compute per-protein standardized mean difference ----
compute_score <- function(sub) {
  hosp     <- sub$NPX[sub$Hospital_admission == 1 & !is.na(sub$NPX)]
  non_hosp <- sub$NPX[sub$Hospital_admission == 0 & !is.na(sub$NPX)]
  
  if (length(hosp) < 2 || length(non_hosp) < 2) {
    return(tibble(VALUE = NA_real_,
                  note = sprintf("skipped: hosp=%d, non_hosp=%d", length(hosp), length(non_hosp))))
  }
  
  mean_hosp     <- mean(hosp)
  mean_non_hosp <- mean(non_hosp)
  
  n1 <- length(hosp); n2 <- length(non_hosp)
  var1 <- var(hosp);  var2 <- var(non_hosp)
  pooled_sd <- sqrt(((n1 - 1) * var1 + (n2 - 1) * var2) / (n1 + n2 - 2))
  
  if (is.na(pooled_sd) || pooled_sd == 0) {
    return(tibble(VALUE = NA_real_, note = "skipped: pooled SD is zero/undefined"))
  }
  
  score <- (mean_hosp - mean_non_hosp) / pooled_sd
  tibble(VALUE = score, note = NA_character_)
}

results <- merged %>%
  group_by(Assay) %>%
  group_modify(~ compute_score(.x)) %>%
  ungroup()

# Report skipped proteins
skipped <- results %>% filter(is.na(VALUE))
if (nrow(skipped) > 0) {
  for (i in seq_len(nrow(skipped))) {
    message(sprintf("Skipping %s: %s", skipped$Assay[i], skipped$note[i]))
  }
}

out_df <- results %>%
  filter(!is.na(VALUE)) %>%
  transmute(NAME = Assay, VALUE = round(VALUE, 2)) %>%
  arrange(desc(VALUE))

if (nrow(out_df) == 0) {
  stop("No protein scores could be computed - check your input data.")
}

write_tsv(out_df, output_path)
message(sprintf("Wrote %d protein scores -> %s", nrow(out_df), output_path))