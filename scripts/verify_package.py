#!/usr/bin/env python3
"""Verify tracked project files against the cleaned GitHub-ready snapshot."""
from pathlib import Path
import hashlib,json,sys
root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'MANIFEST.json').read_text())
failed=[]
for name,want in manifest['sha256'].items():
    p=root/name
    if not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=want:failed.append(name)
if failed:
    print('Changed or missing files:\n'+'\n'.join(failed));sys.exit(1)
print(f"PASS: {len(manifest['sha256'])} delivered files match the snapshot.")
