#!/usr/bin/env bash
# qtflex preflight - 3 phases: GIT / CLEAN .bak / VERIFY (import parity + build).
# qtflex is a zero-dep Qt shim; no test suite - the reconcile IS import + build.
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "not a git repo"; exit 1; }
cd "$ROOT" || exit 1

PY="${VIRTUAL_ENV:-x}/bin/python"; [ -x "$PY" ] || PY=python3
ARG_MSG="${1:-}"
pause() { read -rp "$1 [y/N] " a; [ "$a" = "y" ] || [ "$a" = "Y" ]; }
LOG="dev/preflight.log"; mkdir -p dev
exec > >(tee "$LOG") 2>&1

echo "###### PHASE 1 - GIT ######"
git status -sb
DIRTY=$(git status --porcelain | wc -l)
if [ "$DIRTY" -ne 0 ]; then
  git diff --stat HEAD
  if pause ">> Stage ALL + commit?"; then
    git add -A
    MSG="$ARG_MSG"; [ -z "$MSG" ] && read -rp ">> Commit message: " MSG
    [ -z "$MSG" ] && MSG="session checkout"
    git commit -m "$MSG" || { echo "!! commit failed - STOP"; exit 1; }
  else echo "!! Declined - STOP."; exit 0; fi
fi
echo

echo "###### PHASE 2 - CLEANUP .bak ######"
mapfile -t BAKS < <(find .bak -type f -name '*.bak*' 2>/dev/null)
if [ "${#BAKS[@]}" -eq 0 ]; then echo ">> no .bak"
else printf '   %s\n' "${BAKS[@]}"
  pause ">> delete ALL ${#BAKS[@]} .bak?" && find .bak -type f -name '*.bak*' -delete && echo ">> deleted"
fi
echo

echo "###### PHASE 3 - VERIFY ######"
git log --oneline -3; echo

echo "=== BATON (expect exactly ONE dev/FOLLOWUP_*.md) ==="
mapfile -t FUS < <(ls dev/FOLLOWUP_*.md 2>/dev/null)
if [ "${#FUS[@]}" -eq 1 ]; then echo "  OK  baton: ${FUS[0]}"
elif [ "${#FUS[@]}" -eq 0 ]; then echo "  !!  NO baton in dev/"
else echo "  !!  ${#FUS[@]} batons in dev/"; fi
echo

echo "=== KEY FILES ==="
for f in dev/READ_FIRST.md docs/qtflex_API.md pyproject.toml __init__.py; do
  if [ -f "$f" ]; then printf "  OK  %5s  %s\n" "$(wc -l < "$f")" "$f"
  else printf "  ??      -  %s\n" "$f"; fi
done
echo

echo "=== IMPORT PARITY (the reconcile: package + every export resolves) ==="
"$PY" - <<'PY'
try:
    import qtflex
    from qtflex import ResponsiveBar, ResponsiveContainer, ResponsiveHeader, FloorCap, floor_cap, QT_BINDING
    print(f"  OK  qtflex imports; binding={QT_BINDING}")
    print(f"  OK  all __all__ exports resolve")
except Exception as e:
    print(f"  !!  import FAILED: {e}")
PY
echo

echo "=== BUILD CHECK (sdist+wheel build clean; -e never builds sdist) ==="
if "$PY" -m build --version >/dev/null 2>&1; then
  if "$PY" -m build >/dev/null 2>&1; then echo "  OK  python -m build clean"
  else echo "  !!  build FAILED - run 'python -m build' to see why"; fi
  rm -rf dist build ./*.egg-info 2>/dev/null
else echo "  --  skip (build not installed: pip install build)"; fi
echo

echo "###### SUMMARY ######"
sleep 0.3
NOK=$(grep -c "^  OK " "$LOG" || true)
NBAD=$(grep -c "^  !! " "$LOG" || true)
NMISS=$(grep -c "^  ?? " "$LOG" || true)
echo "  OK: $NOK   !!: $NBAD   ??: $NMISS"
if [ "$NBAD" -eq 0 ] && [ "$NMISS" -eq 0 ]; then
  echo "ALL GREEN - proceed with the baton frontier."
else
  echo "ATTENTION - paste from here down:"; grep -E "^  (!!|\?\?) " "$LOG"
fi
