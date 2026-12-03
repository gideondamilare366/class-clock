# Class Clock Platform Asset Plan

## Source-of-truth artwork

Keep one original vector master and derive platform outputs from it. Do not use generated imagery, generic stock artwork, or gradient-based logo treatments. The Admin Panel uses the existing Class Clock forest-green, green and lime identity.

## Platform outputs

| Platform | Asset requirements | Notes |
|---|---|---|
| Android / Chromium PWA | 192px and 512px PNG; maskable icon with safe-area padding | The operating system/browser may apply its own icon mask |
| iOS / iPadOS | 180px Apple touch PNG; larger source artwork for native packaging | Do not bake rounded corners into the master; iOS applies its own mask |
| Windows | PWA manifest icons plus tile artwork/metadata where required | Tile artwork is distinct from the browser favicon |
| macOS / Safari | PWA icons and a monochrome pinned-tab SVG | Pinned-tab SVG must be a single-colour mask |
| Linux | 192px/512px PWA icons; desktop launcher PNG/SVG when packaging | Launcher integration depends on desktop environment and package format |
| Web browsers | SVG favicon and manifest icons | Browser support for SVG manifest icons varies |

## Current source files

- `public/icons/class-clock-mark.svg`: shared vector mark.
- `public/icons/class-clock-android-maskable.svg`: Android adaptive/maskable source with safe-area composition.
- `public/icons/class-clock-apple.svg`: square Apple touch artwork source.
- `public/icons/class-clock-windows-tile.svg`: Windows tile artwork source.
- `public/icons/class-clock-macos-pinned-tab.svg`: monochrome Safari pinned-tab mask.
- `public/icons/class-clock-linux.svg`: Linux launcher source.

These SVGs are editable source artwork. Before release, rasterize the required PNG sizes, validate transparency and safe areas, and test installation on real devices. This repository does not claim that SVG sources alone satisfy every platform's final packaging requirements.
