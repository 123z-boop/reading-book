import sys
from pathlib import Path

lines = Path(sys.argv[1]).read_text(errors='replace').splitlines()
selected = set(range(max(0, len(lines) - 25), len(lines)))
for index, line in enumerate(lines):
    if 'error:' in line or 'warning:' in line:
        selected.update(range(max(0, index - 2), min(len(lines), index + 5)))
for index in sorted(selected):
    print(lines[index])
