# Store Screenshot Generator

Reproducible pipeline that renders the real ScratchPaper Flutter UI headlessly and composites upload-ready marketing screenshots, promotional banners, and store listing icons for the Apple App Store and Google Play Store.

## Quick Run

```bash
chmod +x tools/screenshots/generate.sh
./tools/screenshots/generate.sh
```

Or run each stage separately:

```bash
flutter test tools/screenshots/capture_test.dart
python3 tools/screenshots/compose.py
```

## Customizing Copy

Edit `tools/screenshots/config.json` to change headlines, subtitles, or banner taglines, then re-run `python3 tools/screenshots/compose.py` (no Flutter re-render needed).

## Outputs

All PNGs are validated as opaque 24-bit RGB (no alpha channel) and under 8 MB.

### Apple App Store (`supplemental/screenshots/apple/`)
- `iphone_6.3/` — **1206 × 2622** (portrait, 4 slides)
- `iphone_duo_outer/` — **1398 × 2034** (portrait, 4 slides)
- `ipad_13/` — **2064 × 2752** (portrait, 4 slides)
- `header_3840x1646.png` — **3840 × 1646** (21:9 product page header)
- `search_results_3840x2560.png` — **3840 × 2560** (3:2 search results banner)

### Google Play (`supplemental/screenshots/google_play/`)
- `phone/` — **1080 × 1920** (portrait, 4 slides)
- `tablet_7in/` — **1440 × 1920** (portrait 3:4, 4 slides)
- `tablet_10in/` — **1920 × 2560** (portrait 3:4, 4 slides)
- `feature_graphic.png` — **1024 × 500** (feature graphic)

### Store Icons (`supplemental/logo/`)
- `logo_appstore_1024.png` — **1024 × 1024** (opaque RGB, derived from `logo_jc_fullbleed_1024.png`)
- `logo_playstore_512.png` — **512 × 512** (opaque RGB, derived from `logo_jc_fullbleed_1024.png`)
