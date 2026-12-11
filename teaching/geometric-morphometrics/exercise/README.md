# Practical training dataset — one user-supplied wing

This dataset contains 20 digitally warped variants of one user-provided insect-wing drawing, for tpsDig2/MorphoJ software training only. They are **not** 20 biological specimens and must not be used for taxonomic claims.

## Files
- images/A_01.png through B_10.png: 20 unlabeled images for digitization.
- starter_images.tps: image paths with LM=0, suitable as a starting point. If tpsDig2 does not recognize the images, regenerate it with tpsUtil from images/.
- landmarks_reference.tps: 20 records with 12 matching reference coordinates each.
- landmarks_reference.nts: NTSYSpc example; for MorphoJ choose its NTSYSpc input option.
- metadata.csv: A and B are simulation labels, not populations.
- landmark_definitions.csv: positional definitions and reference pixels.
- landmarks_reference_long.csv: all point coordinates in tidy format.

## Workflow
1. Open starter_images.tps in tpsDig2 (or generate from images in tpsUtil).
2. Digitize each image with the same 12 landmarks, guided by the figures/wing_12_landmarks_reference.png image in the HTML tutorial.
3. Save your own TPS; compare it with landmarks_reference.tps.
4. Import your TPS into MorphoJ as 2D TPS (no object symmetry).
5. Perform a Procrustes fit, inspect centroid size, and run PCA on covariance matrix.

## Limits
All images are digitally deformed from a single drawing. The points are operational and not anatomically validated vein homologies. Landmark 11 is weakly specified and should be revised before real research. Pixels are not millimeters. Application execution was not tested in this environment.
