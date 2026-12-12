#!/usr/bin/env bash
# Shared cache pruning helpers.

expand_home() {
  local path=$1
  case $path in
    "~") printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s/%s\n' "$HOME" "${path#"~/"}" ;;
    *) printf '%s\n' "$path" ;;
  esac
}

load_config() {
  local config=$1
  python3 - "$config" <<'PY'
import json
import sys

path = sys.argv[1]
try:
    with open(path, "r", encoding="utf-8") as handle:
        data = json.load(handle)
except (OSError, json.JSONDecodeError) as exc:
    print(f"config: {exc}", file=sys.stderr)
    raise SystemExit(2)

age = data.get("age_days")
if not isinstance(age, int) or age < 0:
    print("config: age_days must be a non-negative integer", file=sys.stderr)
    raise SystemExit(2)

targets = data.get("targets")
if not isinstance(targets, list) or not targets:
    print("config: targets must be a non-empty list", file=sys.stderr)
    raise SystemExit(2)

print(f"age\t{age}")
for item in targets:
    if not isinstance(item, dict):
        print("config: target entries must be objects", file=sys.stderr)
        raise SystemExit(2)
    target_path = item.get("path")
    kind = item.get("kind", "cache")
    if not isinstance(target_path, str) or not target_path:
        print("config: target path must be a non-empty string", file=sys.stderr)
        raise SystemExit(2)
    if not isinstance(kind, str) or not kind:
        print("config: target kind must be a non-empty string", file=sys.stderr)
        raise SystemExit(2)
    print(f"target\t{target_path}\t{kind}")

for pattern in data.get("exclude", []):
    if not isinstance(pattern, str) or not pattern:
        print("config: exclude entries must be non-empty strings", file=sys.stderr)
        raise SystemExit(2)
    print(f"exclude\t{pattern}")
PY
}

is_excluded() {
  local name=$1
  shift
  local pattern
  for pattern in "$@"; do
    case $name in
      $pattern) return 0 ;;
    esac
  done
  return 1
}

prune_target() {
  local target=$1
  local age_days=$2
  local apply=$3
  shift 3
  local -a excludes=("$@")
  local removed=0
  local skipped=0
  local file base

  if [[ ! -d $target ]]; then
    printf 'skip missing target: %s\n' "$target"
    return 0
  fi

  while IFS= read -r -d '' file; do
    base=$(basename -- "$file")
    if ((${#excludes[@]} > 0)) && is_excluded "$base" "${excludes[@]}"; then
      skipped=$((skipped + 1))
      continue
    fi
    if [[ $apply -eq 1 ]]; then
      rm -f -- "$file"
      printf 'remove %s\n' "$file"
    else
      printf 'would remove %s\n' "$file"
    fi
    removed=$((removed + 1))
  done < <(find "$target" -type f -mtime +"$age_days" -print0 2>/dev/null)

  printf 'target %s: %d candidate(s), %d excluded\n' "$target" "$removed" "$skipped"
}

run_prune() {
  local config=$1
  local apply=$2
  local age_days=""
  local -a targets=()
  local -a excludes=()
  local tag first second record target_path kind

  while IFS=$'\t' read -r tag first second; do
    case $tag in
      age) age_days=$first ;;
      target) targets+=("$first"$'\t'"$second") ;;
      exclude) excludes+=("$first") ;;
    esac
  done < <(load_config "$config")

  if [[ -z $age_days ]]; then
    printf 'config: missing age_days\n' >&2
    return 2
  fi

  for record in "${targets[@]}"; do
    target_path=${record%%$'\t'*}
    kind=${record#*$'\t'}
    target_path=$(expand_home "$target_path")
    printf 'target kind=%s path=%s age_days=%s\n' "$kind" "$target_path" "$age_days"
    if ((${#excludes[@]} > 0)); then
      prune_target "$target_path" "$age_days" "$apply" "${excludes[@]}"
    else
      prune_target "$target_path" "$age_days" "$apply"
    fi
  done
}
