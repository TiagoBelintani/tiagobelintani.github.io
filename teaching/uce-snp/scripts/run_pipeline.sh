#!/usr/bin/env bash
# Educational sequential Linux pipeline; run one stage at a time.
set -euo pipefail
BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASE"
source config/settings.sh
export LC_ALL=C
STAGE="${1:-help}"
mkdir -p results/{01_reference,02_mapping,03_qc,04_variants,logs}
REF="$BASE/results/01_reference/uce_reference.fasta"
MAN="$BASE/results/normalized_samples.tsv"
LOG="$BASE/results/logs/versions.txt"
need(){ command -v "$1" >/dev/null || { echo "ERROR: missing executable $1" >&2; exit 1; }; }
reference(){
  need python3
  python3 scripts/build_pseudoreference.py --alignments data/uce_alignments \
    --pattern "$ALIGNMENT_PATTERN" --output "$REF" \
    --report results/01_reference/provenance.tsv --max-ambiguous "$MAX_AMBIGUOUS"
  grep -q '^>' "$REF" || { echo 'ERROR: empty reference' >&2; exit 1; }
  need bwa-mem2;need samtools
  bwa-mem2 index "$REF"
  samtools faidx "$REF"
}
prepare(){
  need python3
  python3 scripts/validate_samples.py --manifest config/samples.tsv --output "$MAN"
}
require_inputs(){ [[ -s "$REF" && -s "$MAN" ]] || { echo 'ERROR: run reference and prepare first' >&2; exit 1; }; }
# read manifest using Python to avoid Bash splitting empty TSV fields
read_manifest(){ python3 - "$MAN" <<'PY'
import csv,sys
with open(sys.argv[1]) as h:
 for r in csv.DictReader(h,delimiter='\t'):print('\t'.join(r[k] for k in ['sample_id','read1','read2','singleton1','singleton2','group']))
PY
}
map_reads(){
  require_inputs;need bwa-mem2;need samtools
  while IFS=$'\t' read -r id r1 r2 s1 s2 group; do
    out="$BASE/results/02_mapping/$id";mkdir -p "$out/tmp"
    # Singletons are included only if supplied in the manifest.
    rg="@RG\\tID:${id}\\tSM:${id}\\tLB:UCE\\tPL:ILLUMINA"
    bwa-mem2 mem -t "$THREADS" -R "$rg" "$REF" "$r1" "$r2" \
      | samtools sort -@ "$THREADS" -m "$SORT_MEMORY" -T "$out/tmp/paired" -o "$out/tmp/paired.bam" -
    bams=("$out/tmp/paired.bam")
    if [[ "$s1" != NA ]]; then
      bwa-mem2 mem -t "$THREADS" -R "$rg" "$REF" "$s1" \
        | samtools sort -@ "$THREADS" -m "$SORT_MEMORY" -T "$out/tmp/single1" -o "$out/tmp/single1.bam" -
      bams+=("$out/tmp/single1.bam")
    fi
    if [[ "$s2" != NA ]]; then
      bwa-mem2 mem -t "$THREADS" -R "$rg" "$REF" "$s2" \
        | samtools sort -@ "$THREADS" -m "$SORT_MEMORY" -T "$out/tmp/single2" -o "$out/tmp/single2.bam" -
      bams+=("$out/tmp/single2.bam")
    fi
    if (( ${#bams[@]} == 1 )); then mv "${bams[0]}" "$out/$id.sorted.bam";
    else samtools merge -f -@ "$THREADS" "$out/$id.sorted.bam" "${bams[@]}"; fi
    samtools quickcheck -v "$out/$id.sorted.bam";samtools index "$out/$id.sorted.bam"
    rm -rf "$out/tmp"
    echo "mapped $id"
  done < <(read_manifest)
}
qc(){
  require_inputs;need samtools
  mkdir -p results/03_qc/{initial,marked,depth}
  while IFS=$'\t' read -r id r1 r2 s1 s2 group; do
    bam="results/02_mapping/$id/$id.sorted.bam"
    [[ -s "$bam" ]] || { echo "Missing BAM: $bam" >&2;exit 1; }
    samtools flagstat "$bam" > "results/03_qc/initial/$id.flagstat.txt"
    samtools stats "$bam" > "results/03_qc/initial/$id.stats.txt"
    samtools coverage "$bam" > "results/03_qc/initial/$id.coverage.tsv"
  done < <(read_manifest)
}
markdup(){
  require_inputs;need samtools;mkdir -p results/03_qc/marked
  while IFS=$'\t' read -r id r1 r2 s1 s2 group; do
    dir="results/02_mapping/$id";bam="$dir/$id.sorted.bam";out="$dir/$id.markdup.bam"
    [[ -s "$bam" ]] || { echo "Missing BAM: $bam" >&2;exit 1; }
    mkdir -p "$dir/markdup_temp"
    samtools collate -O -u "$bam" "$dir/markdup_temp/collate" \
      | samtools fixmate -m -u - - \
      | samtools sort -@ "$THREADS" -m "$SORT_MEMORY" -T "$dir/markdup_temp/sort" -u - \
      | samtools markdup -s -f "$dir/$id.markdup.stats.txt" - "$out"
    samtools quickcheck -v "$out";samtools index "$out"
    samtools flagstat "$out" > "results/03_qc/marked/$id.flagstat.txt"
    samtools stats "$out" > "results/03_qc/marked/$id.stats.txt"
    samtools coverage "$out" > "results/03_qc/marked/$id.coverage.tsv"
    rm -rf "$dir/markdup_temp"
    echo "marked $id"
  done < <(read_manifest)
}
depth(){
  require_inputs;need samtools
  printf 'sample\ttotal_bases\tmean_depth\tpct_1x\tpct_3x\tpct_5x\tpct_10x\n' > results/03_qc/depth_summary.tsv
  while IFS=$'\t' read -r id r1 r2 s1 s2 group; do
    bam="results/02_mapping/$id/$id.markdup.bam";[[ -s "$bam" ]] || { echo "Missing $bam" >&2;exit 1; }
    # -G DUP filters marked duplicates (using default samtools depth behavior, explicitly set here).
    samtools depth -aa -G DUP "$bam" | awk -v id="$id" 'BEGIN{OFS="\t"}{n++;sum+=$3;if($3>=1)a++;if($3>=3)b++;if($3>=5)c++;if($3>=10)d++}END{if(n==0)exit 1;printf "%s\t%d\t%.3f\t%.2f\t%.2f\t%.2f\t%.2f\n",id,n,sum/n,100*a/n,100*b/n,100*c/n,100*d/n}' >> results/03_qc/depth_summary.tsv
  done < <(read_manifest)
}
call_variants(){
  require_inputs;need samtools;need bcftools
  list=results/04_variants/bams.list;: > "$list"
  while IFS=$'\t' read -r id r1 r2 s1 s2 group; do
    if [[ "$CALL_GROUP" == all || "$group" == "$CALL_GROUP" ]]; then
      bam="$BASE/results/02_mapping/$id/$id.markdup.bam"
      [[ -s "$bam" ]] || { echo "Missing $bam" >&2;exit 1; }
      echo "$bam" >> "$list"
    fi
  done < <(read_manifest)
  [[ -s "$list" ]] || { echo 'ERROR: no BAMs selected' >&2;exit 1; }
  bcftools mpileup -f "$REF" -b "$list" -q "$MIN_MAPQ" -Q "$MIN_BASEQ" \
    -d "$MAX_DEPTH_PER_SAMPLE" -a FORMAT/DP,FORMAT/AD -Ou \
    | bcftools call -m -v -G - -f GQ -Oz -o results/04_variants/raw_variants.vcf.gz
  bcftools index -f results/04_variants/raw_variants.vcf.gz
  bcftools view -v snps -Oz -o results/04_variants/raw_snps.vcf.gz results/04_variants/raw_variants.vcf.gz
  bcftools index -f results/04_variants/raw_snps.vcf.gz
  bcftools stats -s - results/04_variants/raw_snps.vcf.gz > results/04_variants/raw_snps.per_sample.stats.txt
}
filter_variants(){
  need bcftools; raw=results/04_variants/raw_snps.vcf.gz
  [[ -s "$raw" ]] || { echo 'ERROR: run calling first' >&2;exit 1; }
  d=results/04_variants
  bcftools view -m2 -M2 -v snps -Oz -o "$d/01_biallelic.vcf.gz" "$raw"
  bcftools index -f "$d/01_biallelic.vcf.gz"
  bcftools +setGT "$d/01_biallelic.vcf.gz" -Oz -o "$d/02_masked.vcf.gz" -- \
    -t q -n . -i "FMT/DP<${MIN_DP} | FMT/GQ<${MIN_GQ} | FMT/DP=. | FMT/GQ=."
  bcftools index -f "$d/02_masked.vcf.gz"
  bcftools stats -s - "$d/02_masked.vcf.gz" > "$d/02_masked.per_sample.stats.txt"
  # Exclusion is a separate deliberate decision: edit config/exclude_samples.txt based on QC.
  filtered="$d/02_masked.vcf.gz"
  if [[ -s "$EXCLUDE_SAMPLES" ]]; then
    bcftools query -l "$filtered" | grep -Fvx -f "$EXCLUDE_SAMPLES" > "$d/retained_samples.txt" || true
    [[ -s "$d/retained_samples.txt" ]] || { echo 'ERROR: no retained samples' >&2;exit 1; }
    bcftools view -S "$d/retained_samples.txt" -Oz -o "$d/03_retained_samples.vcf.gz" "$filtered"
    bcftools index -f "$d/03_retained_samples.vcf.gz"
    filtered="$d/03_retained_samples.vcf.gz"
  fi
  bcftools +fill-tags "$filtered" -Oz -o "$d/04_tags.vcf.gz" -- -t AC,AN,AF,MAF,F_MISSING,NS
  bcftools index -f "$d/04_tags.vcf.gz"
  bcftools view -i "INFO/F_MISSING<=${MAX_SITE_MISSING}" -Oz -o "$d/05_missingness.vcf.gz" "$d/04_tags.vcf.gz"
  bcftools index -f "$d/05_missingness.vcf.gz"
  bcftools view -i "INFO/MAF>=${MIN_MAF}" -Oz -o "$d/06_filtered_snps.vcf.gz" "$d/05_missingness.vcf.gz"
  bcftools index -f "$d/06_filtered_snps.vcf.gz"
  bcftools stats -s - "$d/06_filtered_snps.vcf.gz" > "$d/final.per_sample.stats.txt"
  printf 'file\tvariant_count\n' > "$d/retention.tsv"
  for f in "$raw" "$d/01_biallelic.vcf.gz" "$d/02_masked.vcf.gz" "$d/04_tags.vcf.gz" "$d/05_missingness.vcf.gz" "$d/06_filtered_snps.vcf.gz"; do
    printf '%s\t%s\n' "$f" "$(bcftools index -n "$f")" >> "$d/retention.tsv"
  done
}
versions(){
  : > "$LOG"
  for x in python3 bwa-mem2 samtools bcftools; do
    if command -v "$x" >/dev/null; then printf '%s\t%s\n' "$x" "$("$x" --version 2>&1 | head -1 || true)" >> "$LOG";fi
  done
}
case "$STAGE" in
  reference)reference;;prepare)prepare;;map)map_reads;;qc)qc;;markdup)markdup;;depth)depth;;call)call_variants;;filter)filter_variants;;versions)versions;;
  help|*) echo 'Usage: bash scripts/run_pipeline.sh {reference|prepare|map|qc|markdup|depth|call|filter|versions}';;
esac
