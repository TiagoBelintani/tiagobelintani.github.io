# Geometric morphometrics practice dataset

Twelve **synthetic, schematic wing drawings** (PNG), not photographs or biological observations. Intended only for learning the mechanics of digitizing and importing landmarks. Group A and B are artificially perturbed drawings, not real populations or species.

- `images/wing_*.png`: practice drawings, one orientation.
- `metadata.csv`: specimen IDs and artificial group labels.
- `landmark_definitions.csv`: operational definitions of eight *illustrative* landmarks. Do **not** generalize these as homologous landmarks for real taxa.
- `starter_images.tps`: image-linked TPS scaffold. If tpsDig cannot resolve a relative path, recreate image associations using tpsUtil.
- `example_digitized.tps`: reference coordinates for the schematic landmarks, to explore import in MorphoJ; these are provided data, not measured empirical results.

Recommended exercise: mark landmarks 1–8 consistently across all drawings in tpsDig2; save an independent TPS; compare coordinates to the example only as a formatting check. Import into MorphoJ for GPA and exploratory PCA, while recognizing no biological claims can be inferred.
