import pandas as pd
import matplotlib.pyplot as plt
import matplotlib.cm as cm
from mpl_chord_diagram import chord_diagram

# -----------------------------
# 1. Load data
# -----------------------------
edges_file = r"C:\Users\P70095226\Documents\COVID_map\TopLevel_exports\metadata\overview_overlap_acrosstoplevels.csv"
nodes_file = r"C:\Users\P70095226\Documents\COVID_map\TopLevel_exports\metadata\overview_toplevels_proteincount.csv"

# Edges
edges = pd.read_csv(edges_file, sep=";")

# Nodes
nodes = pd.read_csv(nodes_file)
nodes = nodes.rename(columns={'TopLevelPathways':'Node', 'num_unique_proteins':'Size'})

# -----------------------------
# 2. Build node index map
# -----------------------------
all_nodes = nodes['Node'].tolist()
node_to_index = {node: i for i, node in enumerate(all_nodes)}

# -----------------------------
# 3. Build adjacency matrix
# -----------------------------
N = len(all_nodes)
matrix = [[0]*N for _ in range(N)]

for _, row in edges.iterrows():
    s, t, w = row['Source'], row['Target'], row['Overlap']
    if s in node_to_index and t in node_to_index:
        i, j = node_to_index[s], node_to_index[t]
        matrix[i][j] = w
        matrix[j][i] = w

# -----------------------------
# 4. Arc sizes
# -----------------------------
arc_sizes = nodes['Size'].tolist()

# -----------------------------
# 5. Labels: add protein count to name
# -----------------------------
labels = [f"{row.Node} ({row.Size})" for _, row in nodes.iterrows()]

# -----------------------------
# 6. Colors
# -----------------------------
cmap = cm.get_cmap("tab20", N)
colors = [cmap(i) for i in range(N)]

# -----------------------------
# 7. Draw chord diagram
# -----------------------------
fig, ax = plt.subplots(figsize=(12,12))

chord_diagram(
    matrix, 
    names=labels,       # use labels with counts
    ax=ax,
    sort='size',
    width=0.1,
    chordwidth=0.7,
    use_gradient=True,
    colors=colors,
    pad=1,
    arc_sizes=arc_sizes,
    fontsize=6
)

plt.title("Chord Diagram of Pathway Overlaps", fontsize=14)
plt.show()
