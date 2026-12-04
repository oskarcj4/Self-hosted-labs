"""PreToolUse: bloquea comandos peligrosos y cualquier escritura sobre progreso.db.

Claude Code pasa el evento como JSON por stdin. Salir con código 2 bloquea la
herramienta y el mensaje de stderr se devuelve a Claude como motivo.
"""

import json
import re
import sys

DANGEROUS = [
    (r"\brm\s+-[a-z]*r[a-z]*f?\s+(/|~|\$HOME|\.)(\s|$)", "rm -rf sobre /, ~ o el repo"),
    (
        r"\bdocker\s+(system|volume|image|container|network)\s+prune\b",
        "docker prune global",
    ),
    (r"\bdocker\s+volume\s+rm\b", "borrar volúmenes docker"),
    (r"\bdocker\s+(run|create)\b.*--privileged", "contenedor --privileged"),
    (r"\bdocker\s+(run|create)\b.*-v\s*/:/", "montar / del host"),
    (r"\bgit\s+push\b.*(--force|-f\b)", "git push --force"),
    (r"\bgit\s+reset\s+--hard\b", "git reset --hard"),
    (r"\bgit\s+clean\s+-[a-z]*f", "git clean -f"),
    (r"\b(mkfs|fdisk|diskpart|format)\b", "formatear discos"),
    (r"\bdd\s+.*of=/dev/", "dd sobre un dispositivo"),
    (r"\bchmod\s+-R\s+777\b", "chmod -R 777"),
    (r"(curl|wget)\b[^|]*\|\s*(sudo\s+)?(ba)?sh\b", "curl | sh"),
    (r":\(\)\s*\{.*\};\s*:", "fork bomb"),
]

# Sólo lectura permitida sobre progreso.db: cualquier otra mención se bloquea.
DB = "progreso.db"
DB_READ_OK = re.compile(r"^\s*(ls|stat|file|du)\b|sqlite3\s+-readonly\b")

# Tests y configuración de hooks: Claude puede ejecutarlos y leerlos, nunca
# modificarlos. Para cambiarlos, edítalos tú a mano fuera de Claude.
PROTECTED = re.compile(
    r"(^|[\s/\"'=])(tests/|\.claude/hooks/|\.claude/settings[^/\s]*\.json)"
)
WRITE_VERB = re.compile(
    r"\b(rm|rmdir|mv|cp|ln|tee|truncate|chmod|chown|touch|install|unlink|dd)\b"
    r"|\bsed\s+(-[a-z]*\s+)*-i|\bperl\s+-[a-z]*i"
    r"|\bpython3?\s+-c\b|<<"
    r"|>>?\s*[\"']?[^\s&|;]*(tests/|\.claude/)"
    r"|\bgit\s+(checkout|restore|rm|mv|stash|reset|apply|am|cherry-pick|revert)\b"
    r"|\b(Set-Content|Add-Content|Out-File|Remove-Item|Move-Item|Copy-Item|"
    r"New-Item|Rename-Item|Clear-Content)\b",
    re.IGNORECASE,
)


def block(reason):
    print(f"Bloqueado por .claude/hooks/guard.py: {reason}", file=sys.stderr)
    sys.exit(2)


def main():
    event = json.load(sys.stdin)
    tool = event.get("tool_name", "")
    data = event.get("tool_input", {})

    if tool in ("Edit", "Write", "MultiEdit", "NotebookEdit"):
        path = data.get("file_path", "") or data.get("notebook_path", "")
        path = path.replace("\\", "/")
        if path.endswith(DB):
            block("progreso.db está protegido (sólo lo escribe server.py --record)")
        if PROTECTED.search("/" + path):
            block("tests y hooks están protegidos: edítalos a mano, no con Claude")
        return

    if tool not in ("Bash", "PowerShell"):
        return

    cmd = data.get("command", "")
    if PROTECTED.search(cmd.replace("\\", "/")) and WRITE_VERB.search(cmd):
        block("tests y hooks están protegidos: sólo se pueden ejecutar o leer")
    if DB in cmd and not DB_READ_OK.search(cmd):
        block("progreso.db está protegido; usa 'sqlite3 -readonly' para consultarlo")
    for pattern, reason in DANGEROUS:
        if re.search(pattern, cmd, re.IGNORECASE):
            block(reason)


if __name__ == "__main__":
    main()
