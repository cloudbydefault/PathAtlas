# PathAtlas

Native macOS app for understanding folder and file contents — indexed metadata inventory, Explorer navigation, dashboards, and local analysis (offline, read-only).

**Current release:** v0.2

## Requirements

- macOS 15+
- Xcode 16+ (Swift 6)

## Build

```bash
cd PathAtlas
xcodegen generate   # if PathAtlas.xcodeproj is missing
xcodebuild -scheme PathAtlas -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  build
```

## Test

```bash
xcodebuild test -scheme PathAtlas -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData
```

## Run

Recommended (builds, tests, launches the exact DerivedData binary):

```bash
./scripts/run-latest.sh
```

Or open `PathAtlas.xcodeproj` in Xcode, or launch:

`build/DerivedData/Build/Products/Debug/PathAtlas.app`

Confirm the running build via **PathAtlas → About PathAtlas** (build ID includes git commit and UTC timestamp).
