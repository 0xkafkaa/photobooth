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

## ASCII effect

Enabled by default: your live, mirrored camera becomes a real character grid, with glowing mint-green monospaced text on a near-black background. Brightness selects characters from ` .:-=+*#%@`; no camera pixels are drawn underneath. Up to 120 columns and aspect-correct character cells preserve the shape of your face.

Depth comes from local-contrast enhancement, smoothly adapting exposure, and 16 ink-brightness levels: dark eye sockets and shadows recede while cheeks and highlights brighten. This is lighting-based visual depth, not a sensor-derived 3D depth map. Two-scale phosphor bloom adds tight halos and soft light spill while retaining sharp, bold character cores.

Use **Command–Shift–A** to toggle ASCII, **Command–E** to switch to VHS, or **Command–0** for the clean camera. All three are also available in **View** and the right-click menu. ASCII is selected again when the app reopens.

Run the camera-free ASCII rendering smoke test with `bash scripts/test-ascii.sh`.

## VHS effect

Available as an alternative: a worn-tape simulation with reduced signal resolution, horizontally smeared chroma, warm lifted blacks, uneven horizontal sync, animated analog noise, scanlines, bottom-edge head-switching distortion, and occasional rolling tracking faults. A soft, monospaced **PLAY / SP / elapsed counter** display completes the VCR look; it does not indicate recording.

Processing stays local using Core Image. The tape signal is processed at up to 640 pixels wide and scaled back to the camera frame size. Late frames are dropped to keep the preview responsive. Capture prefers 720p and filtering is capped at 30 fps.

Toggle with **Command–E**, **View → VHS Effect**, or **right-click → Toggle VHS Effect**. Selecting VHS replaces ASCII; toggling the selected effect off returns to the clean mirrored view.

Run the camera-free rendering smoke test with `bash scripts/test-vhs.sh`.

## Controls

- **Drag** the preview to move the window.
- **Drag an edge** to resize.
- **Double-click** or **Control–Command–F** to toggle fullscreen.
- **Esc** to leave fullscreen.
- **Command–Shift–A** to toggle ASCII; **Command–E** to toggle VHS.
- **Command–0** for the clean camera.
- **Right-click** for fullscreen, effects, camera settings, and quit.
- **Command–Q** to quit; **Command–H** to hide.

The initial controls hint disappears after four seconds. The macOS camera privacy indicator remains visible as required by the system.

If the camera is unavailable, close other camera apps and reopen Mirror. If access was denied, use **Mirror → Camera Privacy Settings…**, enable access, then reopen.
