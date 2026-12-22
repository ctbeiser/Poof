#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

MODE="${1:-build}"
if [[ $# -gt 0 ]]; then
  shift
fi

if [[ $# -eq 0 ]]; then
  set -- Poof
fi

if ! command -v swiftlint >/dev/null 2>&1; then
  echo "error: SwiftLint is not installed; install it with 'brew install swiftlint'." >&2
  exit 127
fi

case "$MODE" in
  build)
    swiftlint lint \
      --config "$ROOT_DIR/.swiftlint-build.yml" \
      --working-directory "$ROOT_DIR" \
      --strict \
      --quiet \
      --reporter xcode \
      "$@"
    ;;
  lint)
    swiftlint lint \
      --config "$ROOT_DIR/.swiftlint.yml" \
      --working-directory "$ROOT_DIR" \
      --strict \
      --quiet \
      --reporter xcode \
      "$@"
    ;;
  fix|autofix)
    expanded_paths=()
    for path in "$@"; do
      if [[ -d "$path" ]]; then
        while IFS= read -r -d '' swift_file; do
          expanded_paths+=("$swift_file")
        done < <(find "$path" -type f -name '*.swift' -print0 | sort -z)
      else
        expanded_paths+=("$path")
      fi
    done
    if [[ "${#expanded_paths[@]}" -eq 0 ]]; then
      exit 0
    fi

    swiftlint lint \
      --fix \
      --format \
      --config "$ROOT_DIR/.swiftlint-autofix.yml" \
      --working-directory "$ROOT_DIR" \
      --quiet \
      "${expanded_paths[@]}"
    ;;
  lint-autofix)
    swiftlint lint \
      --config "$ROOT_DIR/.swiftlint-autofix.yml" \
      --working-directory "$ROOT_DIR" \
      --strict \
      --quiet \
      --reporter xcode \
      "$@"
    ;;
  *)
    echo "usage: $0 [build|lint|fix|autofix|lint-autofix] [paths...]" >&2
    exit 64
    ;;
esac
