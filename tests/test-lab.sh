#!/usr/bin/env bash
# Test de extremo a extremo de un lab con contenedor.
#
#   1. Construye y arranca el lab.
#   2. check.sh debe FALLAR (el escenario está plantado).
#   3. Aplica solucion/solve.sh dentro del contenedor (como root).
#   4. check.sh debe PASAR.
#   5. Destruye el lab siempre, pase lo que pase.
#
# No toca progreso.db: llama a check.sh directamente, no a ./lab.sh check.
#
# Uso: tests/test-lab.sh <NN>      (ej. tests/test-lab.sh 23)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
N="${1:?Uso: tests/test-lab.sh <NN>}"
DIR="$(find "$ROOT/labs" -maxdepth 1 -type d -name "${N}-*" | head -1)"
[ -n "$DIR" ] || { echo "No existe el lab $N"; exit 1; }
[ -f "$DIR/docker-compose.yml" ] || { echo "SKIP lab $N: sin contenedor"; exit 0; }

C="tc-lab-$N"
compose() { docker compose -f "$DIR/docker-compose.yml" "$@"; }
cleanup() { compose down -v --remove-orphans -t 5 >/dev/null 2>&1; }
trap cleanup EXIT
fail() { echo "FAIL lab $N: $1"; exit 1; }

# Check como lo ejecuta el alumno (usuario analista si existe).
run_check() {
  if docker exec "$C" id analista >/dev/null 2>&1; then
    docker exec "$C" su - analista -c 'bash /opt/lab/check.sh'
  else
    docker exec "$C" bash /opt/lab/check.sh
  fi
}

echo ">>> [$N] build + up"
cleanup
compose up -d --build >/dev/null 2>&1 || fail "docker compose up falló"
sleep 3
docker ps --format '{{.Names}}' | grep -qx "$C" || fail "el contenedor $C no está corriendo"

echo ">>> [$N] check antes de resolver (debe fallar)"
run_check >/dev/null 2>&1 && fail "check.sh pasa sin resolver nada"

SOLVE="$DIR/solucion/solve.sh"
if [ ! -f "$SOLVE" ]; then
  echo "WARN lab $N: sin solucion/solve.sh, sólo se probó el arranque"
  exit 0
fi

echo ">>> [$N] aplicando solve.sh"
docker exec -i "$C" bash -s < "$SOLVE" >/dev/null 2>&1 || fail "solve.sh falló"

echo ">>> [$N] check tras resolver (debe pasar)"
OUT="$(run_check 2>&1)" || { echo "$OUT"; fail "check.sh no pasa tras solve.sh"; }

echo "PASS lab $N"
