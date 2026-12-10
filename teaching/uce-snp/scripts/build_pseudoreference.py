#!/usr/bin/env python3
"""Build a locus-wise UCE pseudoreference from per-locus aligned FASTA files.

Educational implementation: one observed ungapped sequence per locus.
Does not detect paralogy or assess reference bias.
"""
import argparse
import csv
import sys
from pathlib import Path


def read_fasta(path):
    header = None
    seq = []
    with path.open(encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line:
                continue
            if line.startswith(">"):
                if header is not None:
                    yield header, "".join(seq)
                header = line[1:].split()[0]
                if not header:
                    raise ValueError(f"Empty FASTA header in {path}")
                seq = []
            else:
                if header is None:
                    raise ValueError(f"Sequence without FASTA header in {path}")
                seq.append(line)
    if header is not None:
        yield header, "".join(seq)


def clean(seq):
    seq = seq.upper().replace("-", "").replace(".", "")
    return "".join(c if c in "ACGT" else "N" for c in seq)


def run(alignments, out, report, max_ambiguous, pattern):
    if not 0 <= max_ambiguous <= 1:
        raise ValueError("--max-ambiguous must be between 0 and 1")
    paths = sorted(alignments.glob(pattern))
    if not paths:
        raise ValueError(f"No alignment files match {pattern!r} in {alignments}")
    if out.resolve() == report.resolve():
        raise ValueError("FASTA and TSV outputs must be different paths")
    out.parent.mkdir(parents=True, exist_ok=True)
    report.parent.mkdir(parents=True, exist_ok=True)
    retained = 0
    seen = set()
    with out.open("w", encoding="utf-8") as fasta, report.open("w", encoding="utf-8", newline="") as tsv:
        writer = csv.writer(tsv, delimiter="\t")
        writer.writerow(["locus", "status", "selected_sample", "aligned_length", "ungapped_length", "ambiguous_bases", "ambiguous_fraction", "total_sequences", "eligible_sequences"])
        for path in paths:
            locus = path.stem
            if locus in seen:
                raise ValueError(f"Duplicate locus name: {locus}")
            seen.add(locus)
            entries = list(read_fasta(path))
            ids = [x[0] for x in entries]
            if len(set(ids)) != len(ids):
                raise ValueError(f"Duplicate sample IDs in {path}")
            candidates = []
            for sample, aligned in entries:
                ungapped = clean(aligned)
                if not ungapped:
                    continue
                n = ungapped.count("N")
                frac = n / len(ungapped)
                if frac <= max_ambiguous:
                    candidates.append((sample, aligned, ungapped, n, frac))
            if not candidates:
                writer.writerow([locus,"SKIPPED","NA","NA","NA","NA","NA",len(entries),0])
                continue
            candidates.sort(key=lambda x: (-len(x[2]), x[4], x[0]))
            sample, aligned, ungapped, n, frac = candidates[0]
            fasta.write(f">{locus}\n")
            for pos in range(0,len(ungapped),80):
                fasta.write(ungapped[pos:pos+80]+"\n")
            writer.writerow([locus,"SELECTED",sample,len(aligned),len(ungapped),n,f"{frac:.6f}",len(entries),len(candidates)])
            retained += 1
    if retained == 0:
        raise ValueError("All loci were skipped; check input alignments and ambiguity threshold")
    print(f"Input loci: {len(paths)}; retained: {retained}; skipped: {len(paths)-retained}")
    print(f"Reference FASTA: {out}; report: {report}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--alignments", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--max-ambiguous", type=float, default=0.10)
    parser.add_argument("--pattern", default="uce-*.fasta", help="Per-locus FASTA filename glob")
    args = parser.parse_args()
    try:
        run(args.alignments,args.output,args.report,args.max_ambiguous,args.pattern)
    except (ValueError, OSError) as exc:
        print(f"ERROR: {exc}",file=sys.stderr)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
