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

After rebuilding code, quit and reopen Mirror once to run the new version. The build script replaces the executable by rename rather than overwriting a running binary. Color changes within the running app do not require a restart.

Use the app bundle rather than `swift run` so macOS can identify the app and its camera permission description. Local ad-hoc rebuilds may require granting camera permission again; distribution should use a stable Apple signing identity.

## Install in Applications

1. Build with `bash scripts/run.sh --build-only` and quit any running copy of Mirror.
2. In Finder, drag **`dist/Mirror.app`** into **Applications**. Choose **Replace** if an older copy is already installed.
3. Open **Applications → Mirror**. Drag it into the Dock if you want to keep it there.

The app includes an original macOS icon: a glowing ASCII portrait on a dark rounded tile. Its `.icns` bundle contains all standard 16–1024px representations for Finder and Retina Dock rendering. Preview: [`Resources/AppIcon.png`](Resources/AppIcon.png).

To regenerate the artwork, run `bash scripts/generate-icon.sh`, then rebuild and replace the installed app. Future builds also require replacing the copy in Applications. If a pinned Dock item still shows an old icon, remove that item and drag the updated app back in.

## AeroSpace

Mirror uses a floating, nonactivating macOS panel rather than a managed application window. AeroSpace should leave it unmanaged, keeping its screen position unchanged when switching workspaces. It also joins native macOS Spaces and remains visible when other applications activate.

No workspace-change hook or floating rule is needed. Remove any older Mirror `exec-on-workspace-change` hook and `on-window-detected` rule, reload AeroSpace, and reopen Mirror after rebuilding.

## ASCII effect

Enabled by default: a glowing ASCII portrait styled after [`reference.png`](reference.png). Small, spaced `0`/`$` glyphs form a staggered grid on pure black, with teal/green shadows, yellow highlights, and warm pink hot spots. Up to 128 columns and tighter row spacing give the silhouette finer detail. No camera pixels are drawn underneath the text.

Vision person segmentation removes the room behind you, locally on your Mac. Its mask updates at up to 10 fps while the character renderer runs at up to 30 fps. If segmentation is unavailable, the effect falls back to the full frame.

Depth comes from local contrast, subject-only exposure metering, and a 48-step heat palette. This is lighting-based visual depth, not a sensor-derived 3D depth map. Slightly softened glyph cores, tight halos, and broad color spill reproduce the reference's diffuse glow.

Use **Command–Shift–A** to toggle ASCII, **Command–E** to switch to VHS, or **Command–0** for the clean camera. All three are also available in **View** and the right-click menu. ASCII is selected again when the app reopens.

### Character styles

Choose **View → Characters** or **right-click → Characters**, or press **Command–Shift–G** to switch:

- **Symbols** — the existing `0`/`$` style (default).
- **Chinese** — a curated light-to-dense ramp: `一 二 十 工 王 木 林 森`. These characters provide visual texture, not words or sentences.

Chinese uses a CJK font, full-width spaces, square-ish cells, and slightly larger character spacing to keep intricate strokes legible. Colors, glow, background removal, and automatic framing remain unchanged. Switching is live and your choice is remembered across launches; choose Symbols to restore the previous appearance.

### Portrait framing and readable characters

Portrait framing starts enabled. Local face detection gently crops to your face and shoulders, leaving headroom and placing the face above center. Motion is smoothed with a small dead zone; brief missed detections keep the framing steady, and a longer absence eases back to the full view. Zoom is limited to 2.5× and the crop stays inside the camera image. With multiple faces, the largest detected face is used.

Use **Command–Shift–P**, **View → Portrait Framing**, or the right-click menu to compare with the wider view. The setting is remembered. Framing applies only to ASCII; VHS and the clean camera stay unchanged.

The grid adapts to the window's logical width, targeting roughly nine points per Symbols cell or twelve per Chinese cell (up to 128 columns). A small window uses fewer, larger characters instead of shrinking an HD-sized grid into unreadable dots. Retina displays improve raster sharpness without doubling character density. The framed image matches the window aspect ratio, so the preview doesn't crop the portrait a second time.

Run `bash scripts/test-portrait.sh` to test crop geometry, smoothing, face-loss behavior, aspect changes, and output sizing without camera access.

### Color schemes

Choose **View → ASCII Colors** or **right-click → ASCII Colors**, or press **Command–Shift–C** to cycle:

| Scheme | Colors |
| --- | --- |
| Reference | Original green → yellow → pink |
| Aurora | Teal → mint → lime |
| Ocean | Blue → cyan → ice |
| Sunset | Rose → coral → gold |
| Synthwave | Violet → magenta → cyan |
| Amber | Warm amber phosphor |
| Monochrome | Silver → white |

Choosing a scheme switches to ASCII immediately. The selected scheme is remembered across launches; **Reference** restores the original approved colors. All schemes preserve the same glyphs, shading, silhouette, black background, and glow. Color changes apply live without restarting or hiding the panel; Escape does not close Mirror.

Run the camera-free ASCII rendering smoke test with `bash scripts/test-ascii.sh`. Run `bash scripts/test-ui.sh` to check menu actions, saved colors, and floating-panel lifecycle without camera access.

## VHS effect

A camcorder-style treatment tuned to the supplied `clip.mp4`: softer low-resolution detail, animated colored grain (strongest in shadows), subtle chroma bleed/fringing, cool shadows, warmer highlights, gentle highlight bloom, and a short exposure trail. The reference does not have VCR text or damaged-tape artifacts, so **PLAY/SP overlays, scanlines, tracking glitches, and bottom static have been removed**.

VHS center-crops the camera to the clip's **4:3 aspect ratio** without stretching faces. The preview fits that frame inside the floating window with black bars when needed. Other effects keep their existing framing.

Processing stays local using Core Image at up to 720 pixels wide before scaling back to the cropped camera dimensions. One prior unblended frame supplies a brief motion trail; it resets after a pause or format change. Late frames are dropped to keep the preview responsive. Capture prefers 720p and filtering is capped at 30 fps. This approximates the clip's visual treatment; actual lighting, lens, exposure, and camera motion still affect the result. No reference footage or audio is bundled, played, or needed at runtime.

Toggle with **Command–E**, **View → VHS Effect**, or **right-click → Toggle VHS Effect**. Selecting VHS replaces ASCII; toggling the selected effect off returns to the clean mirrored view.

Run the camera-free rendering smoke test with `bash scripts/test-vhs.sh`.

## Cartoon effect

Use **Command–Shift–T**, **View → Cartoon Effect**, or **right-click → Toggle Cartoon Effect** for a live cel-shaded camera: smoother surfaces, flatter saturated colors, and dark contour lines. It runs locally with Core Image and requires no model downloads or uploads. The filter graph works at up to 960 pixels wide, then returns the original camera frame size; late frames are dropped rather than queued.

This is a fast 2D cartoon filter, not a generative redraw into an animated show's characters. Your facial proportions and the room remain those of the camera image. Cartoon uses the full mirrored camera view; ASCII-only framing, characters, and color settings remain unchanged. Toggle again for the clean view, or select ASCII/VHS to return to those modes. ASCII remains the startup mode.

Run `bash scripts/test-cartoon.sh` to test color flattening, ink outlines, opacity, and output dimensions without camera access.

## Controls

- **Drag** the preview to move the window.
- **Drag an edge** to resize.
- **Double-click** or **Control–Command–F** to toggle fullscreen.
- **Esc** to leave fullscreen.
- **Command–Shift–A** to toggle ASCII; **Command–E** to toggle VHS.
- **Command–Shift–T** to toggle Cartoon.
- **Command–0** for the clean camera.
- **Command–Shift–C** to cycle ASCII color schemes.
- **Command–Shift–P** to toggle portrait framing.
- **Command–Shift–G** to switch Symbols / Chinese characters.
- **Right-click** for fullscreen, effects, camera settings, and quit.
- **Command–Q** to quit; **Command–H** to hide.

The initial controls hint disappears after four seconds. The macOS camera privacy indicator remains visible as required by the system.

If the camera is unavailable, close other camera apps and reopen Mirror. If access was denied, use **Mirror → Camera Privacy Settings…**, enable access, then reopen.
