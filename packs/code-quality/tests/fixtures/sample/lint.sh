# Fake lint tool for the safety-net tests: a file that contains BAD has problems. Each problem is
# printed in several layouts, and every one carries the planted marker in its free text.
# Usage: lint.sh EXT [anything...] FILE_OR_FOLDER...   (EXT: py, ts or sql, the gate's language)
ext="$1"; shift
report() {
  echo "$1:3:1: E501 line too long LEAKPLANT9x7Q"
  echo "$1:4:1: LEAKPLANT9x7Q password=LEAKPLANT9x7Q"
  echo "$1(5,2): error TS2322: LEAKPLANT9x7Q is not assignable"
  echo "LEAKPLANT9x7Q/none.py:1:1: E1 no such file"
  echo "error: could not read LEAKPLANT9x7Q"
  bad=1
}
for f in "$@"; do
  if [ -d "$f" ]; then
    for g in $(grep -rl --include="*.$ext" BAD "$f"); do report "${g#./}"; done
  elif [ -f "$f" ] && grep -q BAD "$f"; then
    report "$f"
  fi
done
[ -z "${bad:-}" ]
