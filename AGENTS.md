# AGENTS.md

## Source Practices

Fix the upstream invariant, state model, or control flow that caused a problem instead of layering a patch over its symptoms. If stale derived state, obsolete branches, or fragile cross-view plumbing caused the issue in the touched area, simplify or remove that path.

Prefer typed boundary models over raw dictionaries or half-decoded payloads. Use `String?` only when absence has meaning, keep one source of truth for mutable state, and prefer structs/enums unless identity, shared mutable state, AppKit inheritance, or Objective-C interop requires a class.

Keep side effects at boundaries. Data loading and transformation code should normally return explicit results rather than also mutate unrelated UI state. Use error propagation for genuine failures at parsing, store, and network boundaries, not for ordinary local branching.

Keep controllers and large views as orchestration shells. Extract durable parsing, layout math, transition machinery, or reusable UI behavior into a focused model, helper, controller, store, or child view.

Name files, types, and folders after the domain concept they represent. When code already being changed uses obsolete vocabulary that now describes the wrong concept, rename it rather than allowing one term to mean two things.

Put mutable UI state in the narrowest owner whose lifetime matches it. Keep view-, flow-, draft-, and session-scoped state out of wider controllers or global stores, and keep transient interaction state separate from persistent settings.

Use stable identity for asynchronous work, selection, recycling, and rebuilds. Prefer explicit model IDs, source keys, or UUIDs over array indexes unless the collection is immutable for the lifetime of the decision.

Model multi-step interactions as explicit states and legal transitions, including cancellation and teardown behavior. Keep shared validation, parameter gathering, request routing, failure handling, and optimistic cleanup on one common path instead of duplicating parallel action flows.

Keep domain semantics near the owning model, parser, or store. Put identity, merging, conflict, reconstruction, and selection rules in shared typed helpers rather than reimplementing them in views.

When the same non-trivial behavior appears in multiple flows, extract a shared component with a clear owner. Do not introduce global state, broad observer layers, or event buses when a direct call, injected dependency, or screen-local owner is sufficient.

Deduplicate in-flight work, associate results with the correct owner, reject empty identifiers and unknown event types, recover or retry stale gates, and keep noisy diagnostic logging behind a static or compile-time toggle.

Use weak captures in long-lived closures, Combine sinks, timers, animation completions, and tasks that capture UI or store objects. Keep UI mutation on the main actor.

Avoid blocking the main thread with synchronous I/O, expensive computation, or waits for other work to finish.

Do not use `dispatch_async` or `DispatchQueue.main.async` to mask ordering, layout, or reentrancy bugs.

Treat app-owned static assets and parser setup as invariants. Fail fast when required named assets or static regular expressions are missing or invalid. Handle user and server data as recoverable input.

For SwiftUI views, keep rendering declarative and put non-trivial state transitions in narrow model types or helper methods that can be tested. Avoid doing data loading or durable side effects from view bodies.

After completing a feature or fix, reread the touched files and simplify obvious accidental complexity. Do not churn unrelated code for style-only improvements.

## UI And Interaction

Make gesture and scroll conflicts explicit with recognizer delegates, simultaneous-recognition rules, cancellation, paging locks, or hit-test gates instead of relying on view order or incidental framework behavior.

Separate live interaction updates from settled side effects. During scrolling, dragging, pinching, paging, or scrubbing, update only inexpensive visible state. Defer expensive rebinding, parent notifications, persistence, and cache work until the interaction commits or settles.

Treat layout values as transient during animation. Clamp temporary negative sizes to zero and guard against zero bounds before calculating geometry.

For complex transitions, animate inert snapshots or dedicated transition views that match the first live frame. Do not use live text fields, scroll views, gesture targets, or asynchronously loaded content as temporary animation artifacts.

Preserve existing interaction details when touching UI. Timing, trigger distances, hidden-versus-transparent behavior, safe-area anchoring, appearance variants, preloading, and the actual gesture path are part of correctness.

## Privacy And Copy

Privacy should be thought about principally by keeping data on device and in secure places like iCloud Drive. It does not mean blurring views, hiding the user's data from themself, or redacting data provided to app extensions.

Copy should be as minimal as possible.

## Repository Context And Documentation

Before changing code, inventory `docs/` when it exists and read the documents relevant to the area being changed. Include relevant project maps, architecture notes, and type and data flow documentation.

Use documentation only for information that is not readily understandable by reading the source code. Do not duplicate self-evident implementation details in docs.

Treat stale documentation as a correctness bug. When a change alters architecture, ownership, build behavior, invariants, platform constraints, or durable setup instructions, update the relevant repository documentation in the same change.

Add concise comments only for non-obvious invariants, platform constraints, or intentionally surprising behavior.

## Tests

This repo does not currently have test targets. Do not add test targets, test schemes, test plans, XCTest/Testing dependencies, or test source folders as part of routine changes.

If a future change truly requires executable tests, first document why build, lint, and manual verification are insufficient and why the behavior can be tested with lower risk than leaving it untested. Keep that testing infrastructure scoped to the need and update this guidance in the same change.

If tests are introduced under that exception, focus them on behavior, parsing, migrations, and other meaningful regression risks. Do not add tests for trivial glue or type shapes that Swift already enforces.

## Project Settings

Keep the app target on Swift 6 language mode with warnings as errors, complete strict concurrency, default main-actor isolation, strict memory safety, and explicit `any` existential checking. Fix source issues without weakening these settings.

Keep fast-build overhead low without bypassing lint. Keep explicit inputs and stamp outputs on the Xcode SwiftLint phases so dependency analysis works.

Keep `OS_ACTIVITY_MODE=disable` and `CG_NUMERICS_SHOW_BACKTRACE=YES` in shared launch schemes. Keep `VALIDATE_PRODUCT = YES` for Release and `ENABLE_USER_SCRIPT_SANDBOXING = NO` for the build scripts.

This repository supports native macOS only. Keep `PoofMac` as the sole application target and shared scheme unless platform support intentionally changes.

## Build And Verification

Use the fastest verification script that covers the files you touched.

Use `scripts/verify-fast.sh` for routine source and asset edits. It builds the native `PoofMac` scheme in Debug without signing.

Use `scripts/verify-full.sh` when a change affects project settings, build scripts, schemes, signing-sensitive behavior, packaging, platform support, or release-only settings. It builds `PoofMac` in Release without signing. Both verification scripts use repo-local `DerivedData/`.

Do not report verification as successful when a required build or lint phase failed or was skipped after touching files that it covers.

See `docs/development.md` for additional build and lint guidance.
