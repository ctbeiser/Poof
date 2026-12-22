#!/usr/bin/env bash
set -euo pipefail

# Swift can load the same cached module twice if a workspace symlink and its
# physical path are both used to locate it.
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
derived_data_path="${DERIVED_DATA_PATH:-$repo_root/DerivedData}"
if (( $# == 0 )); then
  export CONFIGURATION="${CONFIGURATION:-Debug}"
elif (( $# == 1 )) && [[ "$1" == "--install" ]]; then
  export CONFIGURATION="${CONFIGURATION:-Release}"
  export INSTALL_DIR="${INSTALL_DIR:-/Applications}"
else
  echo "usage: $0 [--install]" >&2
  exit 64
fi

build_arguments=(build)
if [[ "${RUN_VERBOSE:-0}" != "1" ]]; then
  build_arguments=(-quiet build)
fi

echo "Building signed Poof for macOS ($CONFIGURATION)..."
"$repo_root/scripts/build-macos-signed.sh" "${build_arguments[@]}"

derived_data_path="$(cd "$derived_data_path" && pwd -P)"
app_path="${APP_PATH:-$derived_data_path/Build/Products/$CONFIGURATION/Poof.app}"
exec xcrun swift -swift-version 6 -module-cache-path "$derived_data_path/ModuleCache.noindex" \
  "$repo_root/scripts/launch-macos.swift" "$app_path" "$@"
