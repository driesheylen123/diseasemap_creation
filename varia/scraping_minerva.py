import xml.etree.ElementTree as ET
import csv

filename = "sbgn_ml_coagulation.xml"
tree = ET.parse(filename)
root = tree.getroot()

# Namespaces
ns = {
    "sbgn": "http://sbgn.org/libsbgn/0.3",
    "ns2": "http://www.sbml.org/notes",  # adjust if needed
    "rdf": "http://www.w3.org/1999/02/22-rdf-syntax-ns#",
    "bqbiol": "http://biomodels.net/biology-qualifiers/"
}

proteins = []

for glyph in root.findall(".//sbgn:glyph", ns):
    if glyph.get("class") == "macromolecule":
        # Get label
        label_elem = glyph.find("sbgn:label", ns)
        label = label_elem.get("text") if label_elem is not None else "N/A"

        # Initialize IDs
        uniprot_id = "N/A"
        ensembl_id = "N/A"

        # Look for IDs inside RDF annotations
        for rdf_li in glyph.findall(".//rdf:li", ns):
            resource = rdf_li.get("{http://www.w3.org/1999/02/22-rdf-syntax-ns#}resource")
            if resource:
                if "uniprot:" in resource.lower():
                    uniprot_id = resource.split(":")[-1]
                elif "ensembl:" in resource.lower():
                    ensembl_id = resource.split(":")[-1]

        proteins.append((label, uniprot_id, ensembl_id))

# Remove duplicates and sort
proteins = sorted(set(proteins), key=lambda x: x[0])

# Print
print(f"Found {len(proteins)} proteins:")
for label, uid, eid in proteins:
    print(f"{label} -> UniProt: {uid}, Ensembl: {eid}")

# Save CSV
output_file = "protein_ids_with_uniprot_ensembl.csv"
with open(output_file, "w", newline="") as csvfile:
    writer = csv.writer(csvfile)
    writer.writerow(["Label", "UniProt_ID", "Ensembl_ID"])
    writer.writerows(proteins)

print(f"\nProtein IDs with UniProt and Ensembl saved to '{output_file}'")
