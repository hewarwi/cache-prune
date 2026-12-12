#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BIN="$ROOT/bin/cache-prune"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

check_file() {
  local label=$1
  local path=$2
  if [[ -f $path ]]; then
    pass=$((pass + 1))
    printf 'ok: %s\n' "$label"
  else
    fail=$((fail + 1))
    printf 'not ok: %s\n' "$label" >&2
  fi
}

check_missing() {
  local label=$1
  local path=$2
  if [[ ! -e $path ]]; then
    pass=$((pass + 1))
    printf 'ok: %s\n' "$label"
  else
    fail=$((fail + 1))
    printf 'not ok: %s\n' "$label" >&2
  fi
}

check_status() {
  local label=$1
  local expected=$2
  shift 2
  set +e
  "$@" >/dev/null 2>&1
  local actual=$?
  set -e
  if [[ $actual -eq $expected ]]; then
    pass=$((pass + 1))
    printf 'ok: %s\n' "$label"
  else
    fail=$((fail + 1))
    printf 'not ok: %s (got %d, want %d)\n' "$label" "$actual" "$expected" >&2
  fi
}

mkdir -p "$TMP/cache"
old="$TMP/cache/old.bin"
new="$TMP/cache/new.bin"
locked="$TMP/cache/keep.lock"
printf 'old' > "$old"
printf 'new' > "$new"
printf 'lock' > "$locked"
touch -d '40 days ago' "$old" "$locked"

cat > "$TMP/config.json" <<JSON
{
  "age_days": 30,
  "targets": [
    { "path": "$TMP/cache", "kind": "test" }
  ],
  "exclude": ["*.lock"]
}
JSON

"$BIN" --config "$TMP/config.json" --dry-run > "$TMP/dry.out"
grep -Fq "would remove $old" "$TMP/dry.out"
check_file 'dry run leaves old file' "$old"

"$BIN" --config "$TMP/config.json" --apply > "$TMP/apply.out"
check_missing 'apply removes old file' "$old"
check_file 'apply keeps new file' "$new"
check_file 'apply keeps excluded file' "$locked"
grep -Fq "target $TMP/cache: 1 candidate(s), 1 excluded" "$TMP/apply.out"

cat > "$TMP/invalid.json" <<JSON
{
  "age_days": -1,
  "targets": [{ "path": "$TMP/cache" }]
}
JSON
check_status 'invalid age exits 2' 2 "$BIN" --config "$TMP/invalid.json" --dry-run

printf '%d passed, %d failed\n' "$pass" "$fail"
[[ $fail -eq 0 ]]
