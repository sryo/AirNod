# CLAUDE.md

This file provides guidance to Claude Code when working with code in this repository.

## Project Overview

AirNod is a macOS menu bar application that enables hands-free head gesture control using AirPods (Pro, 3rd gen), AirPods Max, or Beats Fit Pro. Leverages built-in motion sensors for scrolling, clicking, and navigation.

**Bundle ID:** `com.sryo.airnod`
**Deployment target:** macOS 14.0
**Build system:** Xcode project generated via XcodeGen (`project.yml`)

## Development Commands

```bash
# Generate Xcode project from project.yml
xcodegen generate

# Build and run via Xcode
open AirNod.xcodeproj

# Build from command line
xcodebuild -project AirNod.xcodeproj -scheme AirNod build

# Run unit tests (gesture-detection state machines)
xcodebuild -project AirNod.xcodeproj -scheme AirNod test
```

New source files require rerunning `xcodegen generate` — the project's
source globs are resolved at generation time.

### Version Management

The version source of truth is `CFBundleShortVersionString` in `Info.plist`. The `VERSION` file at the project root mirrors it for tooling — keep both in sync. The About tab reads the version from the bundle at runtime.

## Architecture

SwiftUI app with AppKit integration for menu bar.

### Core Components

| File | Purpose |
|------|---------|
| `AirNodApp.swift` | SwiftUI App entry, MenuBarExtra with settings window |
| `HeadphoneMotionManager.swift` | CMHeadphoneMotionManager wrapper; runs the motion-processing pipeline |
| `GestureDetectors.swift` | Pure, unit-tested gesture state machines (smoothing, scroll, clicks, headshake, sneeze guard) |
| `MotionSettings.swift` | Single settings store: persistence, defaults, clamp ranges |
| `MonitorManager.swift` | Multi-monitor support, per-monitor head position calibration keyed by display ID |
| `TrackingStatus.swift` | Shared tracking-state labels/colors for menu and visualizer |
| `MenuBarIcon.swift` | Dynamic crosshair+dot icon; re-renders only when quantized state changes |
| `PreferencesView.swift` | Preferences with General, Permissions, About tabs |
| `HeadVisualizerView.swift` / `FaceView.swift` | Head-position visualizer and its cartoon face |
| `AudioLooper.swift` | Keeps AirPods motion session active via silent audio |

### Gesture Detection

- **Scroll**: Tilt head up/down or left/right
- **Click**: Tilt left (left-click) or right (right-click)
- **Recenter**: Double head-shake recenters tracking
- **Look-away pause**: Auto-pauses when looking away from screen

### Key Patterns

- **CMHeadphoneMotionManager** for AirPods motion sensor access
- **CGEvent synthesis** for mouse/scroll event injection
- **Motion smoothing** with configurable sensitivity and thresholds
- **Headshake detection** via velocity tracking
- **Countdown timer** for recenter with visual feedback
- **@MainActor** on all stateful manager classes; motion/timer callbacks use `MainActor.assumeIsolated`

### Configuration

User-configurable via Settings:
- Gesture sensitivity
- Scroll speed
- Click thresholds
- Look-away detection toggle
- Launch at login

## Important Notes

- Requires Accessibility permission for event synthesis
- AirPods must be connected and worn for motion detection
- No external dependencies - pure Apple frameworks
- Code signing configured for Developer ID (manual signing)
