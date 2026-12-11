#!/usr/bin/env python3
"""
sbml_l3_to_l2.py

Converts an SBML Level 3 file (e.g. a Reactome pathway export) down to
SBML Level 2 Version 4 -- the dialect CellDesigner's "File > Open" can
actually read. It does NOT add any CellDesigner-specific annotations;
CellDesigner generates those itself (species identities, aliases, layout)
when you open a plain SBML file and then re-save it as CellDesigner XML.

Workflow:
    1. python sbml_l3_to_l2.py R-HSA-XXXXXXX.sbml -o R-HSA-XXXXXXX_L2.xml
    2. Open R-HSA-XXXXXXX_L2.xml in CellDesigner (File > Open)
    3. File > Save As... and save it as CellDesigner XML
    4. Upload that saved file to Minerva as a submap

Requires: python-libsbml (pip install python-libsbml --break-system-packages)
"""

import argparse
import sys

try:
    import libsbml
except ImportError:
    sys.exit("Missing dependency. Install with:\n"
              "  pip install python-libsbml --break-system-packages")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                  formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("input", help="Reactome/other SBML file (Level 3)")
    ap.add_argument("-o", "--output", default=None,
                     help="Output path (default: <input>_L2.xml)")
    args = ap.parse_args()

    out_path = args.output or args.input.rsplit(".", 1)[0] + "_L2.xml"

    reader = libsbml.SBMLReader()
    doc = reader.readSBML(args.input)
    if doc.getNumErrors(libsbml.LIBSBML_SEV_ERROR) > 0:
        print("Note: libsbml reported non-fatal errors while reading "
              "(commonly Reactome's layout extension) -- continuing.",
              file=sys.stderr)

    if doc.getModel() is None:
        sys.exit("No <model> could be parsed from the input file -- aborting.")

    props = libsbml.ConversionProperties()
    props.addOption("strict", False)
    props.addOption("setLevelAndVersion", True)
    props.setTargetNamespaces(libsbml.SBMLNamespaces(2, 4))
    if doc.convert(props) != libsbml.LIBSBML_OPERATION_SUCCESS:
        print("Warning: Level/Version conversion reported issues; "
              "writing best-effort result anyway.", file=sys.stderr)

    model = doc.getModel()
    print(f"Converted model: {model.getId()} | "
          f"compartments={model.getNumCompartments()} "
          f"species={model.getNumSpecies()} reactions={model.getNumReactions()}")

    libsbml.writeSBMLToFile(doc, out_path)
    print(f"Wrote SBML Level 2 Version 4 file -> {out_path}")
    print("Open this file in CellDesigner (File > Open), then "
          "File > Save As... to get a proper CellDesigner XML file.")


if __name__ == "__main__":
    main()