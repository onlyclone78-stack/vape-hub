import os
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root/'tests/reporter.test.luau').read_text().replace('__REPORTER__', (root/'scripts/VapeHubReporter.luau').read_text())
with tempfile.TemporaryDirectory() as directory:
    target = Path(directory)/'reporter.luau'
    target.write_text(source)
    subprocess.run([os.environ.get('LUAU_BIN', 'luau'), str(target)], check=True)
