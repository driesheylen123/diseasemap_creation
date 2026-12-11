import json
import csv
from pathlib import Path

json_path = Path(r'P:\FSE_MACSBIO\Heylen, Dries\01_Maastricht_university\02_Data_analyses\COVID_map\result.json')
output_file = Path(r'P:\FSE_MACSBIO\Heylen, Dries\01_Maastricht_university\02_Data_analyses\COVID_map\reactome_mapped_proteins.csv')

# Load JSON
with open(json_path, 'r') as f:
    data = json.load(f)

output_rows = []

# Loop over pathways
for pathway in data.get('pathways', []):
    pathway_name = pathway.get('name', '-')
    pathway_id = pathway.get('stId', '-')  # Add Reactome pathway ID
    entities = pathway.get('data', {}).get('entities', [])
    
    for entity in entities:
        reactome_id = entity.get('id', '-')
        maps_to = entity.get('mapsTo', [])
        mapping_type = entity.get('type', 'Protein')  # Default to Protein if type missing
        
        for m in maps_to:
            if m.get('resource') == 'UNIPROT':
                uni_id = m.get('id')
                output_rows.append({
                    'UniProt ID': uni_id,
                    'Mapping Type': mapping_type,
                    'Reactome Entity ID': reactome_id,
                    'Pathway ID': pathway_id,
                    'Pathway Name': pathway_name
                })

# Add unmapped proteins
for uni_id in data.get('notFound', []):
    output_rows.append({
        'UniProt ID': uni_id,
        'Mapping Type': 'Unmapped',
        'Reactome Entity ID': '-',
        'Pathway ID': '-',
        'Pathway Name': '-'
    })

# Write CSV
with open(output_file, 'w', newline='', encoding='utf-8') as csvfile:
    fieldnames = ['UniProt ID', 'Mapping Type', 'Reactome Entity ID', 'Pathway ID', 'Pathway Name']
    writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
    writer.writeheader()
    for row in output_rows:
        writer.writerow(row)

print(f"CSV file created: {output_file}")
