#!/usr/bin/env python3
"""Validate sample manifest and write normalized paths; no third-party packages."""
import argparse, csv, pathlib, sys
p=argparse.ArgumentParser();p.add_argument('--manifest',required=True);p.add_argument('--output',required=True);a=p.parse_args()
manifest=pathlib.Path(a.manifest).resolve(); root=manifest.parent.parent if manifest.parent.name=='config' else manifest.parent
rows=[]; seen=set()
with manifest.open(newline='') as h:
    rd=csv.DictReader(h,delimiter='\t')
    expected={'sample_id','read1','read2','group'}
    if not expected.issubset(rd.fieldnames or []): sys.exit('ERROR: manifest needs sample_id, read1, read2, group')
    for r in rd:
        sid=r['sample_id'].strip()
        if not sid or any(x in sid for x in ' /\\\t\n'): sys.exit(f'ERROR: unsafe sample ID: {sid!r}')
        if sid in seen: sys.exit(f'ERROR: duplicate sample: {sid}')
        seen.add(sid)
        group=r['group'].strip().lower()
        if group not in {'ingroup','outgroup'}: sys.exit(f'ERROR: invalid group for {sid}')
        row=[sid]
        for field in ('read1','read2','singleton1','singleton2'):
            value=(r.get(field) or '').strip()
            if field in {'read1','read2'} and not value: sys.exit(f'ERROR: missing {field} for {sid}')
            if value:
                path=pathlib.Path(value)
                if not path.is_absolute(): path=root/path
                path=path.resolve()
                if not path.is_file() or path.stat().st_size==0:sys.exit(f'ERROR: FASTQ not found or empty: {path}')
                row.append(str(path))
            else: row.append('NA')
        rows.append(row+[group])
if not rows: sys.exit('ERROR: no samples')
out=pathlib.Path(a.output);out.parent.mkdir(parents=True,exist_ok=True)
with out.open('w',newline='') as h:
    w=csv.writer(h,delimiter='\t');w.writerow(['sample_id','read1','read2','singleton1','singleton2','group']);w.writerows(rows)
print(f'Validated {len(rows)} samples; ingroup={sum(x[-1]=="ingroup" for x in rows)}; output={out}')
