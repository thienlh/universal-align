# Universal Align

A lightweight macOS menu bar app for visually aligning two Macs connected via **Universal Control** (for example, an iMac and a MacBook side-by-side) using a single edge crosshair.

Once aligned, Universal Align updates macOS's native arrangement in **System Settings → Displays → Arrange** and gets out of the way — leaving all pointer movement to macOS Universal Control.

## Build and launch

Requires macOS 14+ and Xcode Command Line Tools (Swift 5.10+).

```sh
bash scripts/build-app.sh
open "build/Universal Align.app"
```

On first launch, grant **Accessibility** permission to **Universal Align** under **System Settings → Privacy & Security → Accessibility** so it can reposition the linked Mac tile inside **Displays → Arrange**.

## Usage

1. Make sure Universal Control is connected between your two Macs.
2. Click **Align** (or pick **Align Now…** from the crosshair menu bar icon).
3. Move the glowing horizontal guide along the edge of your screen until it physically lines up with the **top** (or center/bottom) edge of your linked Mac:
   - Move mouse, scroll, or press `↑` / `↓` (`⌥` for 1px fine nudge, `⇧` for fast).
   - Press `←` / `→` to switch between left and right edges.
   - Press `T` / `C` / `B` to align against the linked Mac's Top, Center, or Bottom edge.
   - Press `Space` to center (`50%`).
4. Click (or press `Return`) to apply, or press `Esc` to cancel.

Universal Align remembers your last layout per side (**Left** / **Right**) and supports **Undo**.
