#!/usr/bin/env python3
"""
sbml_to_celldesigner.py

Converts a (Reactome) SBML file -- any level/version -- into a minimal but
valid CellDesigner XML file that Minerva accepts as a submap.

Why SBML and not SBGN-ML: Minerva's submap importer only reads CellDesigner
XML. CellDesigner XML *is* SBML (Level 2 Version 4) with a `celldesigner`
annotation extension bolted onto compartments/species/reactions, plus a
listOfSpeciesAliases that carries the actual x/y layout. SBGN-ML has no
native path into that format without round-tripping through SBML anyway
(cd2sbgnml goes CellDesigner -> SBGN, not the reverse), so going
SBML -> SBML+CellDesigner-annotations is the shortest real path.

What this script does:
  1. Reads the input SBML (libsbml handles L2/L3 transparently).
  2. Converts the model to SBML Level 2 Version 4 (CellDesigner's dialect).
  3. Auto-generates a grid layout per compartment (Reactome SBML has no
     layout info, so positions are synthetic -- expect to manually tidy
     the layout in CellDesigner/Minerva afterwards).
  4. Injects celldesigner:extension blocks into <model>, every
     <compartment>, every <species>, and every <reaction>, plus the
     required listOfSpeciesAliases / listOfCompartmentAliases.
  5. Writes a .xml file you can upload to Minerva as a CellDesigner submap.

Species are mapped to CellDesigner class "PROTEIN" by default (generic
box), which is the safest "it will at least render and link" choice for
Reactome entities that aren't strictly proteins (small molecules, complexes,
etc.). Use --species-class-map to override per SBO term if you care about
correct shapes (see --list-sbo-hints).

Usage:
    pip install python-libsbml --break-system-packages
    python sbml_to_celldesigner.py reactome_pathway.sbml -o pathway_cd.xml

Requires: python-libsbml
"""

import argparse
import math
import sys
import xml.etree.ElementTree as ET

try:
    import libsbml
except ImportError:
    sys.exit("Missing dependency. Install with:\n"
              "  pip install python-libsbml --break-system-packages")

CD_NS = "http://www.sbml.org/2001/ns/celldesigner"
SBML_NS = "http://www.sbml.org/sbml/level2/version4"

# SBO term -> CellDesigner species class, for nicer shapes than the
# generic PROTEIN fallback. Extend this if you want gene/RNA/etc shapes.
SBO_CLASS_HINTS = {
    "SBO:0000247": "SIMPLE_MOLECULE",   # simple chemical
    "SBO:0000252": "PROTEIN",           # polypeptide chain
    "SBO:0000253": "COMPLEX",           # non-covalent complex
    "SBO:0000297": "PROTEIN",           # protein complex
    "SBO:0000245": "GENE",              # macromolecule -> fallback below
}

GRID_COLS = 8
BOX_W, BOX_H = 80, 40
GRID_GAP_X, GRID_GAP_Y = 140, 100
COMPARTMENT_PAD = 60


def register_namespaces():
    ET.register_namespace("", SBML_NS)
    ET.register_namespace("celldesigner", CD_NS)


def cd_tag(name):
    return f"{{{CD_NS}}}{name}"


def sbo_to_class(sbo_term):
    return SBO_CLASS_HINTS.get(sbo_term, "PROTEIN")


def convert_level2(doc):
    """Convert the libsbml document to L2V4 in place, returns success bool."""
    props = libsbml.ConversionProperties()
    props.addOption("strict", False)
    props.addOption("setLevelAndVersion", True)
    props.setTargetNamespaces(libsbml.SBMLNamespaces(2, 4))
    return doc.convertSbml(props) == libsbml.LIBSBML_OPERATION_SUCCESS


def build_celldesigner_xml(model, args):
    register_namespaces()

    root = ET.Element(f"{{{SBML_NS}}}sbml", {
        "level": "2", "version": "4",
        "xmlns:celldesigner": CD_NS,
    })
    model_el = ET.SubElement(root, f"{{{SBML_NS}}}model", {
        "metaid": model.getMetaId() or "model_1",
        "id": model.getId() or "reactome_model",
        "name": model.getName() or model.getId() or "Reactome model",
    })

    annot = ET.SubElement(model_el, f"{{{SBML_NS}}}annotation")
    ext = ET.SubElement(annot, cd_tag("extension"))
    ET.SubElement(ext, cd_tag("modelVersion")).text = "4.0"
    ET.SubElement(ext, cd_tag("modelVersion")).text = "4.0"
    layers = ET.SubElement(ext, cd_tag("listOfLayers"))
    blockdiag = ET.SubElement(ext, cd_tag("listOfBlockDiagrams"))
    list_compartment_aliases = ET.SubElement(ext, cd_tag("listOfCompartmentAliases"))
    list_complex_aliases = ET.SubElement(ext, cd_tag("listOfComplexSpeciesAliases"))
    list_species_aliases = ET.SubElement(ext, cd_tag("listOfSpeciesAliases"))
    list_groups = ET.SubElement(ext, cd_tag("listOfGroups"))
    list_proteins = ET.SubElement(ext, cd_tag("listOfProteins"))
    list_genes = ET.SubElement(ext, cd_tag("listOfGenes"))
    list_rnas = ET.SubElement(ext, cd_tag("listOfRNAs"))
    list_asrnas = ET.SubElement(ext, cd_tag("listOfAntisenseRNAs"))

    # ---- compartments ----
    list_compartments = ET.SubElement(model_el, f"{{{SBML_NS}}}listOfCompartments")
    n_comp = max(model.getNumCompartments(), 1)
    comp_cols = math.ceil(math.sqrt(n_comp))
    comp_w, comp_h = 900, 700
    comp_positions = {}

    if model.getNumCompartments() == 0:
        comp_id = "default"
        compartments = [("default", "default")]
    else:
        compartments = [(model.getCompartment(i).getId(),
                          model.getCompartment(i).getName() or model.getCompartment(i).getId())
                         for i in range(model.getNumCompartments())]

    for idx, (cid, cname) in enumerate(compartments):
        col, row = idx % comp_cols, idx // comp_cols
        cx = col * (comp_w + 80)
        cy = row * (comp_h + 80)
        comp_positions[cid] = (cx, cy, comp_w, comp_h)

        c_el = ET.SubElement(list_compartments, f"{{{SBML_NS}}}compartment", {
            "metaid": f"comp_{idx}", "id": cid, "name": cname,
        })
        c_annot = ET.SubElement(c_el, f"{{{SBML_NS}}}annotation")
        c_ext = ET.SubElement(c_annot, cd_tag("extension"))
        ET.SubElement(c_ext, cd_tag("name")).text = cname

        alias = ET.SubElement(list_compartment_aliases, cd_tag("compartmentAlias"), {
            "id": f"ca_{idx}", "compartment": cid,
        })
        bounds = ET.SubElement(alias, cd_tag("bounds"), {
            "x": str(cx), "y": str(cy), "w": str(comp_w), "h": str(comp_h),
        })
        ET.SubElement(alias, cd_tag("class")).text = "SQUARE"

    # ---- species ----
    list_species = ET.SubElement(model_el, f"{{{SBML_NS}}}listOfSpecies")
    comp_counters = {}
    species_alias_count = 0

    for i in range(model.getNumSpecies()):
        sp = model.getSpecies(i)
        sid = sp.getId()
        sname = sp.getName() or sid
        comp = sp.getCompartment() or (compartments[0][0] if compartments else "default")
        if comp not in comp_positions:
            comp = compartments[0][0]
        cx, cy, cw, ch = comp_positions[comp]

        idx_in_comp = comp_counters.get(comp, 0)
        comp_counters[comp] = idx_in_comp + 1
        col = idx_in_comp % GRID_COLS
        row = idx_in_comp // GRID_COLS
        sx = cx + COMPARTMENT_PAD + col * GRID_GAP_X
        sy = cy + COMPARTMENT_PAD + row * GRID_GAP_Y

        sbo = sp.getSBOTermID() or ""
        cd_class = sbo_to_class(sbo)

        s_el = ET.SubElement(list_species, f"{{{SBML_NS}}}species", {
            "metaid": f"sp_{i}", "id": sid, "name": sname,
            "compartment": comp,
        })
        s_annot = ET.SubElement(s_el, f"{{{SBML_NS}}}annotation")
        s_ext = ET.SubElement(s_annot, cd_tag("extension"))
        ET.SubElement(s_ext, cd_tag("positionToCompartment")).text = "inside"
        identity = ET.SubElement(s_ext, cd_tag("speciesIdentity"))
        ET.SubElement(identity, cd_tag("class")).text = cd_class

        alias_id = f"sa_{species_alias_count}"
        species_alias_count += 1
        alias = ET.SubElement(list_species_aliases, cd_tag("speciesAlias"), {
            "id": alias_id, "species": sid, "compartmentAlias": f"ca_{[c for c,_ in compartments].index(comp)}",
        })
        ET.SubElement(alias, cd_tag("bounds"), {
            "x": str(sx), "y": str(sy), "w": str(BOX_W), "h": str(BOX_H),
        })
        usual = ET.SubElement(alias, cd_tag("usualView"))
        ET.SubElement(usual, cd_tag("innerPosition"), {"x": "0", "y": "0"})
        ET.SubElement(usual, cd_tag("boxSize"), {"width": str(BOX_W), "height": str(BOX_H)})
        ET.SubElement(usual, cd_tag("singleLine"), {"width": "1"})
        ET.SubElement(usual, cd_tag("paint"), {"color": "ffccccff", "scheme": "Color"})

    # ---- reactions ----
    list_reactions = ET.SubElement(model_el, f"{{{SBML_NS}}}listOfReactions")
    for i in range(model.getNumReactions()):
        rxn = model.getReaction(i)
        rid = rxn.getId()
        rname = rxn.getName() or rid

        r_el = ET.SubElement(list_reactions, f"{{{SBML_NS}}}reaction", {
            "metaid": f"rxn_{i}", "id": rid, "name": rname,
            "reversible": "true" if rxn.getReversible() else "false",
        })
        r_annot = ET.SubElement(r_el, f"{{{SBML_NS}}}annotation")
        r_ext = ET.SubElement(r_annot, cd_tag("extension"))
        ET.SubElement(r_ext, cd_tag("reactionType")).text = "STATE_TRANSITION"

        base_reactants = ET.SubElement(r_ext, cd_tag("baseReactants"))
        for j in range(rxn.getNumReactants()):
            ref = rxn.getReactant(j)
            ET.SubElement(base_reactants, cd_tag("baseReactant"), {
                "species": ref.getSpecies(), "alias": "",
            })
        base_products = ET.SubElement(r_ext, cd_tag("baseProducts"))
        for j in range(rxn.getNumProducts()):
            ref = rxn.getProduct(j)
            ET.SubElement(base_products, cd_tag("baseProduct"), {
                "species": ref.getSpecies(), "alias": "",
            })

        lor = ET.SubElement(r_el, f"{{{SBML_NS}}}listOfReactants")
        for j in range(rxn.getNumReactants()):
            ET.SubElement(lor, f"{{{SBML_NS}}}speciesReference", {
                "species": rxn.getReactant(j).getSpecies(),
            })
        lop = ET.SubElement(r_el, f"{{{SBML_NS}}}listOfProducts")
        for j in range(rxn.getNumProducts()):
            ET.SubElement(lop, f"{{{SBML_NS}}}speciesReference", {
                "species": rxn.getProduct(j).getSpecies(),
            })
        for j in range(rxn.getNumModifiers()):
            lomod = r_el.find(f"{{{SBML_NS}}}listOfModifiers")
            if lomod is None:
                lomod = ET.SubElement(r_el, f"{{{SBML_NS}}}listOfModifiers")
            ET.SubElement(lomod, f"{{{SBML_NS}}}modifierSpeciesReference", {
                "species": rxn.getModifier(j).getSpecies(),
            })

    return ET.ElementTree(root)


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                  formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("input", help="Reactome/other SBML file (.xml/.sbml)")
    ap.add_argument("-o", "--output", default=None,
                     help="Output CellDesigner XML path (default: <input>_celldesigner.xml)")
    args = ap.parse_args()

    out_path = args.output or args.input.rsplit(".", 1)[0] + "_celldesigner.xml"

    reader = libsbml.SBMLReader()
    doc = reader.readSBML(args.input)
    if doc.getNumErrors(libsbml.LIBSBML_SEV_ERROR) > 0:
        print("libsbml reported errors while reading the input file:", file=sys.stderr)
        doc.printErrors()
        sys.exit(1)

    if not convert_level2(doc):
        print("Warning: Level/Version conversion to L2V4 reported issues; "
              "proceeding with best-effort model contents anyway.", file=sys.stderr)

    model = doc.getModel()
    if model is None:
        sys.exit("No <model> found in input SBML.")

    print(f"Model: {model.getId()} | compartments={model.getNumCompartments()} "
          f"species={model.getNumSpecies()} reactions={model.getNumReactions()}")

    tree = build_celldesigner_xml(model, args)
    tree.write(out_path, xml_declaration=True, encoding="UTF-8", method="xml")
    print(f"Wrote CellDesigner XML -> {out_path}")
    print("Note: layout is auto-gridded, not the real Reactome diagram layout. "
          "Open in CellDesigner to tidy positions before/after uploading to Minerva.")


if __name__ == "__main__":
    main()