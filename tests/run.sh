#!/usr/bin/env bash
# Ejecuta los tests de uno o varios labs: primero ESTÁTICO (rápido) y, sólo si
# pasa, DINÁMICO (construye el contenedor, resuelve y valida).
#
# Uso:
#   tests/run.sh 23            un lab
#   tests/run.sh 23 45 101     varios
#   tests/run.sh --static      estático de todos los labs (sin docker)
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

if [ "${1:-}" = "--static" ]; then
  set -- $(find labs -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' -printf '%f\n' | cut -d- -f1 | sort -n)
  only_static=1
fi
[ $# -gt 0 ] || { echo "Uso: tests/run.sh <NN>... | --static"; exit 1; }

failed=()
for n in "$@"; do
  if ! bash tests/test-static.sh "$n"; then failed+=("$n"); continue; fi
  [ -n "${only_static:-}" ] && continue
  bash tests/test-lab.sh "$n" || failed+=("$n")
done

echo "======================================="
if [ ${#failed[@]} -eq 0 ]; then echo "OK: $# lab(s)"; exit 0; fi
echo "FALLAN: ${failed[*]}"; exit 1
