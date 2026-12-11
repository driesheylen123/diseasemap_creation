import json
import csv
from pathlib import Path

json_path = Path(r'P:\FSE_MACSBIO\Heylen, Dries\01_Maastricht_university\02_Data_analyses\COVID_map\result.json')
summary_file = Path(r'P:\FSE_MACSBIO\Heylen, Dries\01_Maastricht_university\02_Data_analyses\COVID_map\reactome_pathway_summary.csv')

# Load JSON
with open(json_path, 'r') as f:
    data = json.load(f)

summary_rows = []

print("\n=== Terminal View: Entities Found / Total per Pathway ===")
print(f"{'Pathway ID':<15} {'Pathway Name':<50} {'Entities Found':<15} {'Total Entities':<15} {'Coverage (%)':<12}")
print("-" * 115)

for pathway in data.get('pathways', []):
    pathway_name = pathway.get('name', '-')
    pathway_id = pathway.get('stId', '-')

    # Look inside data.statistics
    stats_section = pathway.get("data", {}).get("statistics", [])
    stats = next((s for s in stats_section if s.get('resource') == 'UNIPROT'), None)

    if stats:
        entities_found = stats.get('entitiesFound', 0)
        entities_total = stats.get('entitiesCount', 0)
        coverage = round((entities_found / entities_total) * 100, 2) if entities_total else 0
    else:
        entities_found = 0
        entities_total = 0
        coverage = 0

    summary_rows.append({
        'Pathway ID': pathway_id,
        'Pathway Name': pathway_name,
        'Entities Found': entities_found,
        'Total Entities': entities_total,
        'Coverage (%)': coverage
    })

    # Print to terminal
    print(f"{pathway_id:<15} {pathway_name:<50} {entities_found:<15} {entities_total:<15} {coverage:<12}")

# Write summary CSV
with open(summary_file, 'w', newline='', encoding='utf-8') as csvfile:
    fieldnames = ['Pathway ID', 'Pathway Name', 'Entities Found', 'Total Entities', 'Coverage (%)']
    writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
    writer.writeheader()
    for row in summary_rows:
        writer.writerow(row)

print(f"\nSummary CSV file created: {summary_file}")
