#!/usr/bin/env bash
# Edit only these options. Run scripts/run_pipeline.sh from any directory.
THREADS=4
SORT_MEMORY=512M          # memory PER samtools sort thread
MIN_MAPQ=20
MIN_BASEQ=20
MAX_DEPTH_PER_SAMPLE=1000
MIN_DP=3
MIN_GQ=20
MAX_SITE_MISSING=0.20
MIN_MAF=0.05
MAX_AMBIGUOUS=0.10
ALIGNMENT_PATTERN='uce-*.fasta'
# Choose ingroup for population analyses, or all if biologically justified.
CALL_GROUP='ingroup'
# Optional plain-text sample exclusion list, one sample_id per line:
EXCLUDE_SAMPLES='config/exclude_samples.txt'
