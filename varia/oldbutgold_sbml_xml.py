"""
Convert Neo4j SBML (Level 3 v2) → Level 2 v4 for CellDesigner
This simpler approach doesn't need a template - it directly converts your file.
"""

import xml.etree.ElementTree as ET
import sys
import os

# ============================================================================
# CONFIGURATION
# ============================================================================

INPUT_FILE = r"C:\Users\P70095226\Downloads\neo4j_output.sbml"
OUTPUT_FILE = r"C:\Users\P70095226\Downloads\neo4j_for_celldesigner.xml"

# ============================================================================
# MAIN LOGIC
# ============================================================================

def convert_to_level2_v4(input_file, output_file):
    """
    Convert SBML Level 3 v2 → Level 2 v4 by removing incompatible packages.
    """
    
    print("=" * 70)
    print("Neo4j SBML → CellDesigner Converter")
    print("=" * 70)
    
    # Read file
    print(f"\n📖 Reading: {input_file}")
    try:
        tree = ET.parse(input_file)
        root = tree.getroot()
    except Exception as e:
        print(f"✗ Error reading file: {e}")
        return False
    
    # Register namespace to preserve formatting
    ET.register_namespace('', 'http://www.sbml.org/sbml/level2/version4')
    ET.register_namespace('layout', 'http://www.sbml.org/2001/ns/celldesigner')
    
    # Check current version
    print(f"  Current root tag: {root.tag}")
    print(f"  Current attributes: {root.attrib}")
    
    # Get model element with correct namespace
    ns = {'sbml': 'http://www.sbml.org/sbml/level3/version2/core'}
    model = root.find('.//sbml:model', ns)
    if model is None:
        # Try alternative namespaces
        ns = {'sbml': 'http://www.sbml.org/sbml/level3/version2'}
        model = root.find('.//sbml:model', ns)
    if model is None:
        # Try without namespace
        model = root.find('.//model')
    
    if model is None:
        print("✗ Could not find model element")
        return False
    
    # Get species and reactions
    species_list = root.find('.//sbml:listOfSpecies', ns) or root.find('.//listOfSpecies')
    reactions_list = root.find('.//sbml:listOfReactions', ns) or root.find('.//listOfReactions')
    
    if species_list is not None:
        species = species_list.findall('.//sbml:species', ns) or species_list.findall('.//species')
        print(f"  ✓ Found {len(species)} species")
    else:
        print(f"  ⚠ No listOfSpecies found")
    
    if reactions_list is not None:
        reactions = reactions_list.findall('.//sbml:reaction', ns) or reactions_list.findall('.//reaction')
        print(f"  ✓ Found {len(reactions)} reactions")
    else:
        print(f"  ⚠ No listOfReactions found")
    
    # Remove unsupported attributes from root (L3-specific)
    print(f"\n🔄 Updating SBML level and version...")
    root.set('level', '2')
    root.set('version', '4')
    root.set('xmlns', 'http://www.sbml.org/sbml/level2/version4')
    
    # Remove other L3-specific namespaces (keep only SBML and layout)
    l3_namespaces = [
        '{http://www.sbml.org/sbml/level3/version2}',
        'fbc', 'groups', 'render', 'qual', 'distrib', 'multi', 'dyn'
    ]
    
    # Remove incompatible attributes from all elements
    for elem in root.iter():
        # Remove L3-specific attributes
        attrs_to_remove = [attr for attr in elem.attrib.keys() 
                          if any(ns in attr for ns in ['fbc:', 'groups:', 'render:', 'qual:', 'layout:'])]
        for attr in attrs_to_remove:
            del elem.attrib[attr]

    # Remove listOfLayouts safely
    for parent in root.iter():
        for child in list(parent):
            if child.tag.endswith('listOfLayouts'):
                parent.remove(child)
    
    # Write output
    print(f"\n💾 Writing: {output_file}")
    try:
        tree.write(output_file, encoding='utf-8', xml_declaration=True)
        print(f"  ✓ File written successfully")
        file_size = os.path.getsize(output_file)
        print(f"  File size: {file_size} bytes")
    except Exception as e:
        print(f"✗ Error writing file: {e}")
        return False
    
    return True

# ============================================================================
# RUN
# ============================================================================

if __name__ == "__main__":
    if not os.path.exists(INPUT_FILE):
        print(f"✗ Input file not found: {INPUT_FILE}")
        sys.exit(1)
    
    success = convert_to_level2_v4(INPUT_FILE, OUTPUT_FILE)
    
    if success:
        print("\n" + "=" * 70)
        print("SUCCESS!")
        print("=" * 70)
        print(f"✓ Converted file: {OUTPUT_FILE}")
        print(f"\nNEXT STEPS:")
        print(f"1. Open CellDesigner")
        print(f"2. File → Open → {OUTPUT_FILE}")
        print(f"3. Your reactions should now load!")
        print("=" * 70 + "\n")
    else:
        print("\n✗ Conversion failed.")
        sys.exit(1)