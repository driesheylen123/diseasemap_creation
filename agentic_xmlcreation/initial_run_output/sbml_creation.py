import libsbml
import argparse
import os
import re


def sanitize_id(name: str) -> str:
    safe = re.sub(r'[^a-zA-Z0-9_]', '_', name)
    if safe[0].isdigit():
        safe = "_" + safe
    return safe

def parse_sif_line(line: str):
    """
    Parse SIF line handling multiple interaction types.
    Expected format: source [interaction1; interaction2; ...] target
    Returns: (source, interactions_list, target) or None if malformed
    """
    parts = line.strip().split()
    if len(parts) < 3:
        return None
    
    source = parts[0]
    target = parts[-1]
    
    # Everything in between are interactions (may contain semicolons)
    interaction_str = " ".join(parts[1:-1])
    
    # Split by semicolon and strip whitespace
    interactions = [i.strip() for i in interaction_str.split(";")]
    interactions = [i for i in interactions if i]  # Remove empty strings
    
    # Use the first interaction as the primary one (or combine them)
    primary_interaction = interactions[0] if interactions else "INTERACTS"
    
    return source, primary_interaction, target

current_folder = os.path.dirname(os.path.abspath(__file__))
parser = argparse.ArgumentParser(description="Create SBML from a SIF network.")
parser.add_argument("sif_file", nargs="?", default=os.path.join(current_folder, "network.sif"))
parser.add_argument("-o", "--output", help="Output SBML path (default: <SIF name>.sbml)")
args = parser.parse_args()
sif_file = args.sif_file
sbml_file = args.output or os.path.splitext(sif_file)[0] + ".sbml"

doc = libsbml.SBMLDocument(2, 1)
model = doc.createModel()
model.setId("SIF_Model")
model.setName("Basic model from SIF file")

comp = model.createCompartment()
comp.setId("default")
comp.setName("default")
comp.setSize(1)
comp.setConstant(True)

species_dict = {}
reaction_dict = {}  # Track reactions to avoid duplicates

with open(sif_file, "r") as f:
    for line in f:
        result = parse_sif_line(line)
        if result is None:
            print("Skipping malformed line:", line.strip())
            continue

        source, interaction, target = result

        # Add species if not already present
        for s in [source, target]:
            if s not in species_dict:
                sid = sanitize_id(s)
                sp = model.createSpecies()
                sp.setId(sid)
                sp.setName(s)
                sp.setCompartment("default")
                sp.setBoundaryCondition(False)
                sp.setConstant(False)
                species_dict[s] = sp

        # Create reaction key to avoid duplicates for the same source-target pair
        reaction_key = (source, target)
        
        if reaction_key not in reaction_dict:
            # Add reaction only once per source-target pair
            reaction = model.createReaction()
            reaction.setId(sanitize_id(f"{source}_to_{target}"))
            reaction.setName(f"{source} {interaction} {target}")
            reaction.setReversible(False)

            reactant = reaction.createReactant()
            reactant.setSpecies(sanitize_id(source))
            reactant.setStoichiometry(1)
            reactant.setConstant(True)

            product = reaction.createProduct()
            product.setSpecies(sanitize_id(target))
            product.setStoichiometry(1)
            product.setConstant(True)
            
            reaction_dict[reaction_key] = reaction
        else:
            # Update name if different interaction type (optional)
            existing_reaction = reaction_dict[reaction_key]
            current_name = existing_reaction.getName()
            new_name = f"{source} {interaction} {target}"
            if interaction not in current_name:
                existing_reaction.setName(f"{current_name}; {interaction}")

print("Conversion finished")
print("Total unique nodes in SIF:", len(species_dict))
print("Total unique edges (reactions):", len(reaction_dict))
print("Total SBML species:", model.getNumSpecies())
print("Total SBML reactions:", model.getNumReactions())

libsbml.writeSBMLToFile(doc, sbml_file)
print(f"SBML file written to: {sbml_file}")
chk = libsbml.readSBML(sbml_file)
print("Reread:", chk.getModel().getNumSpecies(), "species,",
      chk.getModel().getNumReactions(), "reactions")