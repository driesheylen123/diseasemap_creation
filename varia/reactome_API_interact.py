import requests
import pandas as pd
import os

# === Step 1: Read UniProt IDs from Excel file (column 'UniprotID') ===
input_file = r"P:\FSE_MACSBIO\Heylen, Dries\01_Maastricht_university\02_Data_analyses\COVID_map\postcovid_proteindata.xlsx"
df = pd.read_excel(input_file)
input_dir = os.path.dirname(input_file)

print("Columns detected:", df.columns.tolist())
print("First 5 rows:\n", df.head())

if "UniprotID" not in df.columns:
    raise ValueError("Excel file must contain a column named 'UniprotID'")

proteins = df["UniprotID"].dropna().astype(str).tolist()

# === Step 2: Submit to Reactome Analysis Service ===
url = "https://reactome.org/AnalysisService/identifiers/"
data = "\n".join(proteins)
headers = {"Content-Type": "text/plain"}

response = requests.post(url, data=data, headers=headers)

output_lines = []

if response.status_code == 200:
    result = response.json()
    
    # === Summary of mapping ===
    analyzed_entities = result.get("entities", [])
    mapped_ids = [e["id"] for e in analyzed_entities if e.get("mapped", False)]
    not_mapped_ids = [e["id"] for e in analyzed_entities if not e.get("mapped", False)]
    
    output_lines.append("=== Reactome Mapping Summary ===")
    output_lines.append(f"Total submitted proteins: {len(proteins)}")
    output_lines.append(f"Mapped to Reactome: {len(mapped_ids)}")
    output_lines.append(f"Not mapped: {len(not_mapped_ids)}\n")
    
    # Save unmapped IDs to a file
    unmapped_file = os.path.join(input_dir, "reactome_unmapped_ids.txt")
    with open(unmapped_file, "w") as f:
        f.write("\n".join(not_mapped_ids))
    output_lines.append(f"Unmapped IDs written to: {unmapped_file}\n")
    
    # === Detailed Pathway Mapping ===
    pathways = result.get("pathways", [])
    output_lines.append("=== Detailed Pathway Mapping ===\n")
    
    for p in pathways:
        pathway_name = p.get("name", "Unknown")
        pathway_id = p.get("stId", "Unknown")
        entities_info = p.get("entities", {})
        mapped_count = entities_info.get("found", 0)
        mapped_ids_list = entities_info.get("exp", [])  # may be empty
        output_lines.append(f"Pathway: {pathway_name}")
        output_lines.append(f"  - Proteins mapped (count): {mapped_count}")
        output_lines.append(f"  - Protein IDs: {mapped_ids_list}")
        output_lines.append(f"  - Pathway ID: {pathway_id}\n")
else:
    error_msg = f"Error: {response.status_code} - {response.text}"
    output_lines.append(error_msg)

# === Step 3: Write results to file ===
output_file = os.path.join(input_dir, "reactome_results.txt")
with open(output_file, "w", encoding="utf-8") as f:
    f.write("\n".join(output_lines))

# === Step 4: Print to console ===
print("\n".join(output_lines))
print(f"\nResults written to: {output_file}")
