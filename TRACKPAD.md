# Poof trackpad gestures

Run `scripts/run-macos.sh` to try the workspace build or `scripts/install-macos.sh` to install and launch the Release build. See the [development guide](docs/development.md) for signing and verification.

## Trying the gestures

Open Poof from the menu bar. In **Set up Poof**, click **Allow** to open the corresponding pane in System Settings. Set up **Send Shortcuts** first, then **Monitor Trackpad**. macOS may prompt you to restart Poof after enabling Input Monitoring. The gesture guide replaces setup once macOS reports access.

Poof checks Input Monitoring and event posting through Core Graphics. Posting shortcuts and intercepting matching clicks use the event-posting permission. Poof does not request separate Accessibility API trust. On macOS 27.3 and later, [Apple groups event posting under System & App Protection Override](https://developer.apple.com/forums/thread/857997). The pane was previously called Device Control and Data Access or Accessibility. [Choose Apps](https://support.apple.com/en-us/149699) can limit access to selected apps where offered. It may leave system-wide input handling unavailable.

While the menu or Diagnostics window is open, Poof shows the shortcut it recognizes without sending it. Matching clicks are still suppressed when the event tap is available. Each filled circle represents one detected finger. The positions illustrate the count only.

With both windows closed, click with four or five fingers to close the window or tab on release. A deeper press quits the active app as soon as force is recognized and cancels the pending close. Lift or ease off to rearm. **Quit Poof** stops monitoring.

Select **Start at Login** to launch Poof automatically when you sign in. If macOS requires approval, Poof opens Login Items in System Settings.

Hold **Option** in the menu to replace the checkbox with **Diagnostics**. The window shows the event tap status, last gesture, peak pressure and shortcut decision. **Copy Diagnostics** includes recent finger counts, native downs, decisions and cancellations.

## Pressure fallback

These thresholds use raw MultitouchSupport units and apply only when native clicks are unavailable.

| Fingers | Click above | Force above | Release below |
| --- | ---: | ---: | ---: |
| 4 | 175 | 650 | 70 |
| 5 | 200 | 600 | 70 |

A native click can happen well before those thresholds. In a local capture, four native four-finger downs arrived with the latest pressure at 106, 102, 94 and 105. Two presses peaked at just 163 and 156. A five-finger press reached native stage 2 at a recorded peak of 516. A detector using the fallback thresholds with system feedback enabled would miss all three transitions. The private button callback registered successfully but reported no changes for these presses.

## How Poof chooses one shortcut

- Leave system feedback enabled. Match a native left mouse-down to a four- or five-contact frame received in the last 80 ms. Use receipt time on the main run loop because the two input clocks have different origins. If several trackpads qualify, prefer the highest pressure.
- Start tracking movement at mouse-down. Swallow the matching down, drags and up by mouse event number. Hold the close until the matching mouse-up. The separate contact stream can report full lift before the tap delivers the final pressure events.
- Subscribe to Quartz gesture events (29) at the session tap. During a matched click, convert those events to `NSEvent` and consume only the ones that decode as `.pressure` (34). Requesting 34 directly at the Quartz tap silently loses the pressure stream. The installed mask should be `0x20000046`.
- Send Command-Q once on the first stage 2 event. The stage can change with a `stageTransition` of zero. Ignore subsequent stages and suppress the pending Command-W on release. The native path relies on system feedback and uses raw pressure only for matching devices and diagnostics.
- If the tap is unavailable, use the table's thresholds on pressure devices and the primary button level on mechanical devices. This fallback cannot suppress the underlying mouse click. A raw force transition in this mode requests one click using `CGSActuateDeviceWithPattern` pattern 1, falling back to AppKit level-change feedback. Switching between native clicks and fallback input resets the recognizers.
- A change between four and five contacts preserves a pending press. A sixth contact, more than 6 mm of travel by a tracked finger, a frame gap over 350 ms, switching foreground apps or Spaces, or entering or leaving the preview cancels a pending shortcut.

## Private interfaces

The following details were checked against macOS 27.4 on arm64. Recheck the layout after system updates.

- `MTGetPathFrame` and `MTAlg_IssueContactFrameCallbacks` provide at most 32 records, each 96 bytes long. The callback borrows the frame buffer only for its duration.
- `mt_FillMTContactDirectFromBinary` and `mt_FillMTContactDirectFromPrecise` write the path at 0x10, stage at 0x14, pressure at 0x34 and position in millimeters at 0x44 and 0x48. Only stages 3 and 4 count. Hovering and departing fingers can still occupy records.
- `mt_PostButtonStateCallbacks` passes current and previous button levels. Only devices without pressure support register for this callback.
- `MTDeviceStart` with flag 0x20000000 allows `MTDeviceScheduleOnRunLoop` to schedule delivery on the main run loop. The monitor retains the device list and one callback owner per device until callbacks are unregistered and the device stops.

## Verification

Build and lint cannot check frame ordering. Manual presses cannot reliably reproduce exact threshold boundaries or missing intermediate frames. Replay local samples and synthetic frames through the decoder, recognizer and event tap with posting and haptics disconnected. This exercises the decisions without closing windows. No test target is needed.

For each finger count, check a light native click, a stage 2 press below the raw force threshold, high raw pressure without stage 2, duplicate stage reports, lift before the final stage event and repeated clicks without lifting. Expect one shortcut per press. Check swipes, a sixth finger, hover-only frames, interrupted gestures and a one-finger click immediately after lift. None should trigger a shortcut. Check the raw fallback separately at its exact boundaries. Finish by checking real hardware with the menu open.
