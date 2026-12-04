#!/usr/bin/env bash
# Test ESTÁTICO de un lab: revisa los ficheros sin arrancar nada.
#
#   - Ficheros obligatorios presentes.
#   - Sintaxis de todos los .sh (bash -n) y shellcheck si está instalado.
#   - docker-compose.yml válido, container_name tc-lab-NN, puertos sólo en 127.0.0.1.
#     (privileged no se avisa: la mayoría de labs lo necesita a propósito.)
#   - Dockerfile: copia check.sh a /opt/lab/ y no usa ADD remoto ni "latest".
#   - solucion/solve.sh presente (sin él el test dinámico no puede validar).
#
# Uso: tests/test-static.sh <NN>
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
N="${1:?Uso: tests/test-static.sh <NN>}"
DIR="$(find "$ROOT/labs" -maxdepth 1 -type d -name "${N}-*" | head -1)"
[ -n "$DIR" ] || { echo "No existe el lab $N"; exit 1; }

errors=0; warns=0
err()  { echo "  ERROR: $1"; errors=$((errors+1)); }
warn() { echo "  WARN:  $1"; warns=$((warns+1)); }

echo ">>> [$N] estático: $(basename "$DIR")"

for f in RETO.md solucion/SOLUCION.md solucion/GUIA.md; do
  [ -f "$DIR/$f" ] || err "falta $f"
done

# Sintaxis de todos los scripts del lab.
while IFS= read -r sh; do
  # Algunos .sh son Python u otro intérprete: sólo se revisan los de shell.
  head -1 "$sh" | grep -qE '^#!.*(python|node|perl)' && continue
  bash -n "$sh" 2>/dev/null || err "sintaxis bash rota en ${sh#$DIR/}"
  if command -v shellcheck >/dev/null; then
    shellcheck -S error "$sh" >/dev/null 2>&1 || warn "shellcheck (errores) en ${sh#$DIR/}"
  fi
done < <(find "$DIR" -name '*.sh' -type f)

# Labs sin contenedor (guías): no hay más que revisar.
if [ ! -f "$DIR/docker-compose.yml" ]; then
  echo "  (guía sin contenedor)"
else
  COMPOSE="$DIR/docker-compose.yml"
  for f in Dockerfile check.sh; do [ -f "$DIR/$f" ] || err "falta $f"; done

  docker compose -f "$COMPOSE" config -q >/dev/null 2>&1 || err "docker-compose.yml no es válido"
  grep -q "container_name: tc-lab-$N\b" "$COMPOSE" || err "container_name debe ser tc-lab-$N"

  # Puertos publicados: todos atados a 127.0.0.1 (nunca expuestos a la red).
  grep -E '^\s*-\s*"?[0-9]+:[0-9]+' "$COMPOSE" >/dev/null \
    && err "hay puertos publicados sin 127.0.0.1"

  DF="$DIR/Dockerfile"
  grep -qE '^COPY\b.*\bcheck\.sh\b.*/opt/lab/' "$DF" || err "el Dockerfile no copia check.sh a /opt/lab/"
  grep -qE '^ADD\s+https?://' "$DF" && err "ADD remoto en el Dockerfile (usa curl con versión fija)"
  grep -qE '^FROM\s+[^ ]+:latest\b' "$DF" && warn "imagen base con :latest"

  [ -f "$DIR/solucion/solve.sh" ] || warn "sin solucion/solve.sh: el test dinámico no puede validar la solución"
fi

echo "  $errors errores, $warns avisos"
[ "$errors" -eq 0 ]
