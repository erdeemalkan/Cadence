# Cadence

**Rhythm in every frame.**

![macOS](https://img.shields.io/badge/macOS-14.0%2B-0c1f18?style=flat-square&logo=apple&logoColor=7be0ad)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-0c1f18?style=flat-square&logo=swift&logoColor=7be0ad)
![Python](https://img.shields.io/badge/Python-3.10%2B-0c1f18?style=flat-square&logo=python&logoColor=7be0ad)
![License](https://img.shields.io/badge/License-MIT-7be0ad?style=flat-square)
![Version](https://img.shields.io/badge/Version-1.0.0-112b21?style=flat-square)

Cadence is a native macOS utility built to standardize and sequentially number photo and video folders. Mixed media formats across cameras, phones, and cloud backups often break thumbnails or sort inconsistently. Cadence converts every photo to **PNG**, every video to **MP4**, keeps PNG files at or under **80 MB** for reliable cloud previews, and renames everything sequentially without leading zeros.

## Install (Single DMG)

1. Go to the **Releases** page on the right side of this repository.
2. Download `Cadence.dmg`.
3. Open `Cadence.dmg` and drag **Cadence.app** into your `Applications` folder.

> On first launch, if macOS warns about an unsigned developer app, right-click `Cadence.app` and select **Open**.

## Screenshots

### Main Workspace & Sort Criteria
![Cadence Main Window](assets/screenshot-main.svg)

### Requirements & Auto Setup
![Cadence Requirements Panel](assets/screenshot-requirements.svg)

## Features

- **Standardized Conversion:** Photos to `.png` (via native macOS `sips`), videos to `.mp4` (via `ffmpeg`).
- **80 MB Cloud Preview Ceiling:** Automatically resizes oversized PNGs to stay at or below 80 MB.
- **Flexible Sort Criteria:** Choose between `Photos First`, `Videos First`, or `Mixed` (alphabetical single counter).
- **Optional Prefix:** Output `1.png`, `2.mp4` or add a label such as `Photo 1.png`, `Photo 2.mp4`.
- **Liquid Glass HUD:** Translucent dark-emerald AppKit/SwiftUI interface with drag-and-drop folder selection.
- **Selectable Live Log:** Inspect real-time operations and copy logs in one click.
- **Built-in Requirements Check:** Detects `sips`, `Python 3`, `Homebrew`, and `ffmpeg` with one-click installation for missing tools.

## Project Structure

```text
Cadence/
├── .github/
│   ├── ISSUE_TEMPLATE/bug_report.md
│   └── workflows/release.yml        # Automated CI test + DMG build + Release
├── assets/
│   ├── screenshot-main.svg
│   └── screenshot-requirements.svg
├── docs/
│   └── ARCHITECTURE.md              # Swift <-> Python JSON bridge overview
├── scripts/
│   └── build_dmg.sh                 # Builds Cadence.app and dist/Cadence.dmg
├── src/
│   ├── images/                      # App artwork and generated .icns icon
│   ├── python/
│   │   ├── cadence_core.py          # Media conversion, resizing, sorting engine
│   │   └── cadence_engine.py        # CLI JSON bridge
│   └── swift/
│       └── CadenceApp.swift         # Native macOS Liquid Glass HUD
├── tests/
│   └── test_cadence_core.py         # Unit tests for prefix and media scanning
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
└── README.md
```

## Build from Source

```zsh
python3 -m unittest discover -s tests
./scripts/build_dmg.sh
```

The installer will be generated at `dist/Cadence.dmg`.

## How Automated Releases Work

Push a version tag (for example `v1.0.0`) to GitHub:

```zsh
git tag v1.0.0
git push origin v1.0.0
```

GitHub Actions automatically runs tests, builds `Cadence.dmg` on a `macos-14` runner, and attaches it to the **Releases** tab—keeping the main repository clean and lightweight while giving users a single-click DMG download.

## License

Released under the [MIT License](LICENSE).
