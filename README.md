# cache-prune

`cache-prune` is a small Bash utility for removing stale model and package cache files. It reads a JSON manifest, compares each regular file's modification time with a configured age, and reports candidates before anything is deleted. Dry-run is the default; `--apply` is explicit.

## Quick start

```sh
git clone https://github.com/hewarwi/cache-prune
cd cache-prune
bin/cache-prune --config config/cache-prune.json --dry-run
```

A dry run prints one line per candidate and a summary per target:

```text
target kind=model path=/home/user/.cache/huggingface age_days=30
would remove /home/user/.cache/huggingface/models--old/model.bin
target /home/user/.cache/huggingface: 1 candidate(s), 0 excluded
target kind=package path=/home/user/.cache/pip age_days=30
skip missing target: /home/user/.cache/pip
```

To delete the reported files:

```sh
bin/cache-prune --config config/cache-prune.json --apply
```

## How it works

The entry point resolves its own directory, loads `lib/cache-prune.sh`, and validates the manifest through Python's standard `json` module. For each configured target, the library runs `find` with `-mtime +N`, filters basenames against the exclude list, and either prints or removes matching regular files. The traversal is shallow by design: only files directly inside a target are considered, which keeps cache roots and nested model directories predictable. Missing targets are reported and skipped rather than treated as failures.

## Configuration

The default manifest lives at `config/cache-prune.json`:

```json
{
  "age_days": 30,
  "targets": [
    { "path": "~/.cache/huggingface", "kind": "model" },
    { "path": "~/.cache/pip", "kind": "package" }
  ],
  "exclude": ["*.lock", "*.json"]
}
```

`age_days` must be a non-negative integer. Each target needs a non-empty `path`; `kind` is an optional label used in output. Exclude entries are shell glob patterns matched against the file basename. A leading `~` expands to `$HOME`.

## Output and exit codes

Dry-run lines begin with `would remove`; apply lines begin with `remove`. Each target ends with a candidate and exclusion count. Exit status `0` means the run completed, `2` means the manifest or arguments were invalid. Missing target directories do not fail the run.

## Project layout

- `bin/cache-prune`: command entry point and argument parsing.
- `lib/cache-prune.sh`: manifest loading, filtering, and pruning.
- `config/cache-prune.json`: default cache roots and age policy.
- `tests/run-tests.sh`: temporary-directory regression tests.

## Development and tests

```sh
bash -n bin/cache-prune lib/cache-prune.sh tests/run-tests.sh
tests/run-tests.sh
```

The test runner creates isolated cache directories, sets old timestamps, and checks dry-run, apply, exclusion, and invalid-manifest behavior. ShellCheck is expected to pass at error severity.

## Limitations and license

The utility uses filesystem modification time only; it does not inspect cache metadata, symlinks, or directory ages. It also assumes GNU `find` and `touch` semantics. Released under the MIT license.
