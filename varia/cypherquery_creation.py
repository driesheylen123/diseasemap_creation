import os
import pandas as pd

# Path to your folder
input_folder = r"C:\Users\P70095226\Documents\COVID_map\TopLevel_exports"
output_folder = os.path.join(input_folder, "Cypher_queries")

os.makedirs(output_folder, exist_ok=True)

# Cypher query template
cypher_template = """WITH [
  {protein_list}
] AS proteinIDs

MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN proteinIDs
  AND p2.id IN proteinIDs
  AND id(p1) < id(p2)
RETURN p1, r, p2
"""

for file_name in os.listdir(input_folder):
    if file_name.lower().endswith(".csv"):  # only CSV files
        file_path = os.path.join(input_folder, file_name)

        # Read CSV (comma-separated)
        df = pd.read_csv(file_path, sep=",")  

        # Extract unique UniProt IDs
        unique_ids = sorted(df["UniProt.ID"].dropna().unique())

        # Format IDs for Cypher
        protein_list = ",".join([f"'{uid}'" for uid in unique_ids])

        # Fill in template
        cypher_query = cypher_template.format(protein_list=protein_list)

        # Write output
        output_file = os.path.splitext(file_name)[0] + "_cypher_query.cql"
        output_path = os.path.join(output_folder, output_file)

        with open(output_path, "w") as f:
            f.write(cypher_query)

        print(f"✅ Wrote query for {file_name} → {output_file}")
