"""PostToolUse: tras editar un fichero de un lab con contenedor, lo testea
con tests/run.sh (estático y, si pasa, dinámico).

Ficheros que disparan el test: Dockerfile, docker-compose.yml, check.sh,
setup/*, solucion/solve.sh. Si el test falla, sale con 2 para que Claude vea
la salida y lo corrija.
"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TRIGGER = re.compile(
    r"labs/(\d+)-[^/]+/(Dockerfile|docker-compose\.yml|check\.sh|setup/.+|solucion/solve\.sh)$"
)


def find_bash():
    """En Windows, "bash" a secas puede ser el de WSL (sin docker): usa Git Bash."""
    git = shutil.which("git")
    if os.name == "nt" and git:
        candidate = Path(git).resolve().parents[1] / "bin" / "bash.exe"
        if candidate.exists():
            return str(candidate)
    return shutil.which("bash") or "bash"


def main():
    event = json.load(sys.stdin)
    path = event.get("tool_input", {}).get("file_path", "").replace("\\", "/")
    m = TRIGGER.search(path)
    if not m:
        return

    lab = m.group(1)
    res = subprocess.run(
        [find_bash(), "tests/run.sh", lab],
        cwd=ROOT, capture_output=True, text=True, timeout=540,
    )
    out = (res.stdout + res.stderr).strip()
    if res.returncode != 0:
        print(f"Test del lab {lab} FALLA:\n{out}", file=sys.stderr)
        sys.exit(2)
    print(out)


if __name__ == "__main__":
    main()
