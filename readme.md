<div align="center">

# Post-COVID Disease Map: Creation Workflow

**Files, queries and scripts used to build the layered post-COVID disease map in Minerva**

### 🌐 [**Project website: driesheylen123.github.io/postcovid_diseasemap**](https://driesheylen123.github.io/postcovid_diseasemap/)

[![Website](https://img.shields.io/badge/Website-postcovid__diseasemap-1f6feb?style=for-the-badge)](https://driesheylen123.github.io/postcovid_diseasemap/)
[![Disease map](https://img.shields.io/badge/Open%20the-Disease%20Map%20in%20Minerva-2da44e?style=for-the-badge)](https://postcovid.elixir-luxembourg.org/minerva/index.html?id=OL_phenotype_layer2_0&perfectMatch=false&z=4&x=1535&y=1105.25&modelId=416&backgroundId=2)

[Website](https://driesheylen123.github.io/postcovid_diseasemap/) ·
[About](https://driesheylen123.github.io/postcovid_diseasemap/about.html) ·
[Systems](https://driesheylen123.github.io/postcovid_diseasemap/systems.html) ·
[Proteomics maps](https://driesheylen123.github.io/postcovid_diseasemap/proteomics-maps.html) ·
[Contact](https://driesheylen123.github.io/postcovid_diseasemap/contact.html)

</div>

---

## About the project

Many post-COVID patients have persistent symptoms (dysautonomia, post-exertional malaise, fatigue, cognitive problems) without a mechanistic explanation. We propose a shared origin: **persistent neuroinflammation and disrupted brain control of immune, autonomic and endocrine function**, including blood-brain barrier disruption and viral persistence.

To study how these systems interact, we integrate clinical, imaging, proteomic, immune and viral data into one open, layered disease map built in [Minerva](https://minerva.pages.uni.lu/) on community standards (WikiPathways, Disease Maps), so others can reuse, extend or contribute.

| | |
|---|---|
| **45** patients | **20** controls |
| **6** data types | **3** map levels (system, tissue, molecular) |

The Post-INFECT study includes participants from the VeCosCO, DECI-LOCO and COVAS cohorts, with questionnaires, MRI and [18F]FDG PET imaging, and blood profiling (immune phenotyping, viral persistence, proteomics, monocyte epigenetics).

### Coverage of the map

| System | Status |
|---|---|
| Central nervous system | In first version |
| Immune system | In first version |
| Cellular metabolism | In first version |
| Vascular system (blood coagulation layer) | In development |
| Gastrointestinal system | Planned |
| Musculoskeletal system | Planned |

> Full details on objectives, data and status are on the [project website](https://driesheylen123.github.io/postcovid_diseasemap/about.html). This repository holds the material behind the map-building workflow.

---

## Repository structure

```text
diseasemap_creation/
├── agentic_xmlcreation/                 # VS Code agent workflow: Cypher queries, JSON outputs and scripts that generate the map XML
├── TopLevel_exports/                    # Exports for the Gene Ontology top-level categories
├── covid19diseasemap_downloaded_maps/   # Maps and images downloaded from Minerva
├── visuals/                             # Figures and images
├── buttons/                             # Button graphics used for the map
├── varia/                               # Miscellaneous supporting files
└── readme.txt
```

---

## Workflow: from measured proteins to an annotatable map

The same workflow applies to every system-focused dataset (details on the [proteomics maps page](https://driesheylen123.github.io/postcovid_diseasemap/proteomics-maps.html)).

```mermaid
flowchart LR
    A[Measured proteins] --> B[GO top-level<br/>categories]
    B --> C[Clinical Knowledge Graph<br/>Cypher queries]
    C --> D[JSON output<br/>interaction network]
    D --> E[SBML / XML]
    E --> F[Minerva map]
```

1. **Measured proteins:** all proteins in the dataset are used. Olink sub-panels are arbitrary subdivisions and are not used as categories.
2. **GO top-level categories:** Gene Ontology top-level terms define the categories; each holds the measured proteins that belong to it. A protein can belong to more than one category.
3. **Clinical Knowledge Graph query:** the proteins of each category are queried in the CKG for reactions among them (Cypher).
4. **SBML to annotatable map:** each interaction network is converted to SBML (XML) and uploaded to Minerva, where it can be annotated and overlaid with data.

---

## Creating the map: LLM-assisted, GIMP and Inkscape

### Option 1: LLM agent in VS Code (recommended)

An AI coding agent in VS Code takes the CKG Cypher results (JSON) and generates the SBML/XML for Minerva with scripts. Everything the agent works with lives in `agentic_xmlcreation/`:

- **Cypher queries** that retrieve interactions per category from the CKG
- **JSON outputs** returned by those queries
- **Script files** that convert the JSON into map XML

This is the fastest and most reproducible route: rerunning the scripts on a new dataset rebuilds the map. Review the generated XML in Minerva before use.

### Option 2: Inkscape (vector editing)

Use [Inkscape](https://inkscape.org/) to draw or adjust vector graphics (SVG): layouts, pathway illustrations and icons. Best for scalable figures that need clean, editable shapes.

### Option 3: GIMP (raster editing)

Use [GIMP](https://www.gimp.org/) to edit raster images (PNG/JPG), for example the screenshots downloaded from Minerva, backgrounds and button graphics. Best for cropping, retouching and compositing.

---

## Clinical Knowledge Graph (CKG)

The [**Clinical Knowledge Graph**](https://github.com/MannLabs/CKG) is the knowledge source for the known reactions among proteins.

- Open-source platform (Python, MIT license) to build a graph database from experimental data and public biomedical databases, and to automate knowledge discovery on it.
- In its original description it holds more than 16 million nodes and 220 million relationships from sources such as UniProt, STRING, IntAct, Reactome, SIGNOR and CORUM, plus ontologies including GO.
- 🔗 [GitHub: MannLabs/CKG](https://github.com/MannLabs/CKG) · [Documentation](https://ckg.readthedocs.io)

---

## Images from Minerva

All images in this repository were downloaded from the Minerva disease map and its sub-maps (see `covid19diseasemap_downloaded_maps/` and `visuals/`). The live map is the reference version: [open the disease map](https://postcovid.elixir-luxembourg.org/minerva/index.html?id=OL_phenotype_layer2_0&perfectMatch=false&z=4&x=1535&y=1105.25&modelId=416&backgroundId=2).

---

## Key reviews and recent research

Foundational papers behind the disease map:

1. Reiss AB, et al. *Neurol Int.* 2023. [doi:10.3390/neurolint15030052](https://doi.org/10.3390/neurolint15030052)
2. Peluso MJ, et al. *Cell.* 2024. [doi:10.1016/j.cell.2024.07.054](https://doi.org/10.1016/j.cell.2024.07.054)
3. Schwab JD, et al. *Comput Struct Biotechnol J.* 2020. [doi:10.1016/j.csbj.2020.03.001](https://doi.org/10.1016/j.csbj.2020.03.001)
4. Komaroff AL, et al. *Front Med.* 2023. [doi:10.3389/fmed.2023.1187163](https://doi.org/10.3389/fmed.2023.1187163)

<!-- Add the reviews and recent studies from the lab presentation here, one numbered line each. -->

---

## Funding and affiliation

Maastricht Centre for Systems Biology and Bioinformatics (MaCSBio), Maastricht University.
Funded by ZonMw (project number 11080022410017).

**Contact:** see the [project website](https://driesheylen123.github.io/postcovid_diseasemap/contact.html).
