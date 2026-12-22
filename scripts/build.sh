#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

mode="${1:-macos}"
if [[ $# -gt 0 ]]; then
  shift
fi

project="${PROJECT:-$repo_root/Poof.xcodeproj}"
scheme="${SCHEME:-PoofMac}"
configuration="${CONFIGURATION:-Debug}"
derived_data_path="${DERIVED_DATA_PATH:-$repo_root/DerivedData}"
destination="${MACOS_DESTINATION:-platform=macOS,arch=$(uname -m)}"

if [[ "$destination" != *"platform=macOS"* ]]; then
  echo "error: MACOS_DESTINATION must select a native macOS destination." >&2
  exit 64
fi

case "$mode" in
  macos)
    # Xcode removes previous products as stale when the output path changes
    # inside one build database. Keep unsigned builds separate from live apps.
    derived_data_path="$derived_data_path/Unsigned"
    signing_args=(
      CODE_SIGNING_ALLOWED=NO
      CODE_SIGN_STYLE=Manual
    )
    ;;
  macos-signed)
    signing_args=(
      -allowProvisioningUpdates
      CODE_SIGNING_ALLOWED=YES
      CODE_SIGNING_REQUIRED=YES
      CODE_SIGN_STYLE="${CODE_SIGN_STYLE:-Automatic}"
    )
    if [[ -n "${DEVELOPMENT_TEAM:-}" ]]; then
      signing_args+=(DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM")
    fi
    ;;
  *)
    echo "usage: $0 [macos|macos-signed] [xcodebuild action or option ...]" >&2
    exit 64
    ;;
esac

args=(
  -disableAutomaticPackageResolution
  -project "$project"
  -scheme "$scheme"
  -configuration "$configuration"
  -destination "$destination"
  -derivedDataPath "$derived_data_path"
  COMPILER_INDEX_STORE_ENABLE="${COMPILER_INDEX_STORE_ENABLE:-NO}"
  ENABLE_DEBUG_DYLIB="${ENABLE_DEBUG_DYLIB:-NO}"
  ENABLE_TESTABILITY="${ENABLE_TESTABILITY:-NO}"
  ENABLE_PREVIEWS="${ENABLE_PREVIEWS:-NO}"
  STRING_CATALOG_GENERATE_SYMBOLS="${STRING_CATALOG_GENERATE_SYMBOLS:-NO}"
  SWIFT_EMIT_LOC_STRINGS="${SWIFT_EMIT_LOC_STRINGS:-NO}"
  "${signing_args[@]}"
)

if [[ $# -eq 0 ]]; then
  set -- build
fi

xcodebuild "${args[@]}" "$@"
