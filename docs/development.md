# Development Guidance

## Build And Verification

The project has one target and shared scheme, `PoofMac`. It requires macOS 26.4 or later and uses Swift 6 language mode. CI uses Xcode 27.0 with Swift 6.4. Install SwiftLint with `brew install swiftlint` before building.

| Command | Purpose |
| --- | --- |
| `scripts/verify-fast.sh` | Build an unsigned Debug app for the host Mac, as CI does. |
| `scripts/verify-full.sh` | Check the unsigned Release build after build, platform, packaging, or project changes. |
| `scripts/build-macos.sh` | Pass additional actions or options to the unsigned macOS build. |
| `scripts/build-macos-signed.sh` | Build with a local signing identity. Set `DEVELOPMENT_TEAM` to override the project team. |
| `scripts/run-macos.sh` | Build and launch a signed Debug copy from this workspace. |
| `scripts/install-macos.sh` | Build a signed Release copy, install it at `/Applications/Poof.app`, and launch it. Set `INSTALL_DIR="$HOME/Applications"` for a per-user install. |

Both launch commands verify the signature and quit running copies, including builds with the previous bundle identifier, to keep a single global trackpad listener active. The installer verifies a staged copy before replacing an existing Poof app. Set `CONFIGURATION` to override the build configuration or `RUN_VERBOSE=1` for full build output.

Poof uses `me.whydontyoulove.PoofMac`. macOS may ask for permissions again. See [Trackpad gestures](../TRACKPAD.md) for permissions and testing without sending shortcuts.

Conductor’s Run action finishes once Poof launches in the menu bar. The scripts resolve workspace symlinks so Xcode and the Swift launcher see the same path to cached modules.

The macOS scripts select the host architecture by default. Use `MACOS_DESTINATION` for a different native Mac destination. Keep signing, installation, and launching local. The unsigned builds do not verify the signing identity or runtime permissions.

Verification passes `-disableAutomaticPackageResolution` and disables the compiler index store, debug dylib generation, testability, previews, string catalog symbol generation, and localized string extraction. The project has no SwiftPM dependencies. Avoid adding package resolution or caching infrastructure unless dependencies are introduced.

## DerivedData And Timing

Keep build products in the worktree's ignored `DerivedData/` directory. Unsigned Mac verification uses its own build database in `DerivedData/Unsigned/` so Xcode cannot remove the running signed app as a stale output. Use `scripts/time-build.sh` for an incremental macOS build with Xcode's timing summary. Set `CLEAN=1` for a clean build.

## Lint

CI runs ShellCheck and actionlint. To repeat these checks locally, install them with `brew install shellcheck actionlint`, then run `shellcheck scripts/*.sh scripts/git-hooks/pre-commit` and `actionlint` from the repository root.

SwiftLint runs in strict mode. The base configuration checks safety, correctness, and accessibility, including image labels and button traits. Keep broad style and size rules separate from build checks.

- Xcode runs `scripts/swiftlint.sh build` during builds. Missing SwiftLint is a build error.
- Run `scripts/swiftlint.sh lint` for the base rules and `scripts/swiftlint.sh fix` to apply the separate formatting rules in `.swiftlint-autofix.yml`. CI checks that formatting leaves the Swift sources unchanged.
- Install the optional pre-commit hook with `scripts/install-git-hooks.sh`. It sets `core.hooksPath` to `scripts/git-hooks`. The hook formats and re-stages staged Swift files, then runs lint. It stops before formatting if any staged Swift file has unstaged edits.
