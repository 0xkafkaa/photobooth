# Mirror

A minimal native macOS camera mirror. The live preview fills an always-on-top, borderless, shadow-free window: no title bar, frame, or persistent controls. Video is mirrored like Photo Booth and cropped to fill the window. No recording, microphone access, or uploads.

## Run

Requires macOS 13+ and Apple's command-line tools (`xcode-select --install`).

```sh
bash scripts/run.sh
```

Allow camera access when macOS asks. The script builds and ad-hoc signs `dist/Mirror.app`, then opens it. You can later open that app directly in Finder. To build without launching:

```sh
bash scripts/run.sh --build-only
```

Use the app bundle rather than `swift run` so macOS can identify the app and its camera permission description. Local ad-hoc rebuilds may require granting camera permission again; distribution should use a stable Apple signing identity.

## AeroSpace

Mirror uses a floating, nonactivating macOS panel rather than a managed application window. AeroSpace should leave it unmanaged, keeping its screen position unchanged when switching workspaces. It also joins native macOS Spaces and remains visible when other applications activate.

No workspace-change hook or floating rule is needed. Remove any older Mirror `exec-on-workspace-change` hook and `on-window-detected` rule, reload AeroSpace, and reopen Mirror after rebuilding.

## VHS effect

Enabled by default: a worn-tape simulation with reduced signal resolution, horizontally smeared chroma, warm lifted blacks, uneven horizontal sync, animated analog noise, scanlines, bottom-edge head-switching distortion, and occasional rolling tracking faults. A soft, monospaced **PLAY / SP / elapsed counter** display completes the VCR look; it does not indicate recording.

Processing stays local using Core Image. The tape signal is processed at up to 640 pixels wide and scaled back to the camera frame size. Late frames are dropped to keep the preview responsive. Capture prefers 720p and filtering is capped at 30 fps.

Toggle with **Command–E**, **View → VHS Effect**, or **right-click → Toggle VHS Effect**. The clean view remains mirrored. The effect resets to enabled when the app reopens.

Run the camera-free rendering smoke test with `bash scripts/test-vhs.sh`.

## Controls

- **Drag** the preview to move the window.
- **Drag an edge** to resize.
- **Double-click** or **Control–Command–F** to toggle fullscreen.
- **Esc** to leave fullscreen.
- **Command–E** to toggle the VHS effect.
- **Right-click** for fullscreen, VHS, camera settings, and quit.
- **Command–Q** to quit; **Command–H** to hide.

The initial controls hint disappears after four seconds. The macOS camera privacy indicator remains visible as required by the system.

If the camera is unavailable, close other camera apps and reopen Mirror. If access was denied, use **Mirror → Camera Privacy Settings…**, enable access, then reopen.
