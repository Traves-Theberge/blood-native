"""List root package manifests and literal native function names in an Expo checkout."""
import csv
import json
from pathlib import Path
import re
import subprocess
import sys

repo = Path(sys.argv[1])
revision = subprocess.check_output(['git','-C',str(repo),'rev-parse','HEAD'],text=True).strip()
packages = repo / 'packages'
output = csv.writer(sys.stdout, lineterminator='\n')
output.writerow(['package','version','ios_declarations','android_declarations','source'])

def functions(folder, suffix):
    names = set()
    for path in folder.rglob('*.'+suffix):
        if 'Tests' in path.parts or path.stem.endswith('Tests'):
            continue
        text = path.read_text(errors='replace')
        names.update(re.findall(r'\b(?:Static|Async|Concurrent)?Function\s*\(\s*"([\w.]+)"',text))
    return ' '.join(sorted(names))

for manifest in sorted([*packages.glob('*/package.json'),*packages.glob('@*/*/package.json')]):
    p = manifest.parent
    package = json.loads(manifest.read_text())
    output.writerow([package.get('name',p.name),package.get('version',''),
                     functions(p/'ios','swift'),functions(p/'android/src/main','kt'),
                     f'https://github.com/expo/expo/tree/{revision}/{p.relative_to(repo)}'])
