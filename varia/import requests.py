import requests
from collections import defaultdict
import time
import re
import os
import ast

def get_top_level_pathways():
    """Fetch all human top-level pathways."""
    url = "https://reactome.org/ContentService/data/pathways/top/9606"  # 9606 = Homo sapiens
    response = requests.get(url)
    response.raise_for_status()
    return response.json()

def get_contained_events(top_id):
    """Get all descendant pathways of a top-level pathway."""
    url = f"https://reactome.org/ContentService/data/pathway/{top_id}/containedEvents"
    response = requests.get(url)
    response.raise_for_status()
    return response.json()

def build_child_to_top_map():
    """Build a mapping of child stId → list of top-level pathways it belongs to."""
    top_pathways = get_top_level_pathways()
    child_to_top = defaultdict(list)

    for top in top_pathways:
        top_id = top['stId']
        top_name = top['displayName']
        events = get_contained_events(top_id)

        for e in events:
            if isinstance(e, dict) and 'stId' in e:
                child_to_top[e['stId']].append(top_name)
            elif isinstance(e, str):
                child_to_top[e].append(top_name)

    return child_to_top

def extract_pathway_info(file_path):
    """
    Extract R-HSA IDs and found/total ratios from results file.
    Returns a dict: {r_hsa_id: (found, total)}
    """
    r_hsa_pattern = re.compile(r"Pathway ID:\s*(R-HSA-\d+)")
    mapping_pattern = re.compile(r"- Proteins mapped:\s*(\{.*\})")
    
    pathway_info = dict()
    
    with open(file_path, "r", encoding="utf-8") as f:
        lines = f.readlines()
    
    for i, line in enumerate(lines):
        r_hsa_match = r_hsa_pattern.search(line)
        if r_hsa_match:
            r_hsa_id = r_hsa_match.group(1)
            
            # Look back a few lines for the "Proteins mapped" dict
            found, total = 0, 0
            for j in range(max(i-3, 0), i):
                map_match = mapping_pattern.search(lines[j])
                if map_match:
                    dict_str = map_match.group(1)
                    try:
                        d = ast.literal_eval(dict_str)
                        found = d.get('found', 0)
                        total = d.get('total', 0)
                    except:
                        found, total = 0, 0
                    break
            
            pathway_info[r_hsa_id] = (found, total)
    
    return pathway_info

if __name__ == "__main__":
    start_time = time.time()

    # Input and output paths
    input_file = r"P:\FSE_MACSBIO\Heylen, Dries\01_Maastricht_university\02_Data_analyses\COVID_map\reactome_results.txt"
    output_file = os.path.join(os.path.dirname(input_file), "reactome_topLevel_results_sorted.txt")

    # Build the top-level lookup map
    child_to_top = build_child_to_top_map()

    # Extract R-HSA IDs and found/total ratios
    pathway_info = extract_pathway_info(input_file)

    # Build results list with top-level pathways and Found/Total
    results = []
    for r_hsa_id, (found, total) in pathway_info.items():
        top_levels = child_to_top.get(r_hsa_id, [])
        ratio = f"{found}/{total}" if total > 0 else "0/0"
        frac = found / total if total > 0 else 0
        line = (r_hsa_id, ', '.join(top_levels) if top_levels else 'Not found', ratio, frac)
        results.append(line)

    # Sort by fraction descending
    results.sort(key=lambda x: x[3], reverse=True)

    # Write to file
    with open(output_file, "w", encoding="utf-8") as f:
        f.write("R-HSA_ID\tTopLevelPathways\tFound/Total\n")
        for r_hsa_id, tops, ratio, _ in results:
            f.write(f"{r_hsa_id}\t{tops}\t{ratio}\n")

    # Print summary
    for r_hsa_id, tops, ratio, _ in results:
        print(f"{r_hsa_id}: Top-level pathways: {tops} | Found/Total: {ratio}")

    end_time = time.time()
    minutes, seconds = divmod(end_time - start_time, 60)
    print(f"\nResults saved to: {output_file}")
    print(f"Script runtime: {int(minutes)}m {seconds:.2f}s")
