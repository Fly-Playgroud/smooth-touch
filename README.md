# Smooth Touch

A macOS menu bar app that makes long drags and long text selections on the trackpad painless.

When your finger reaches the edge of the trackpad mid-drag, the pointer keeps moving in that direction for as long as your finger stays in the edge band — no more lifting and re-gripping halfway through a selection.

## Features

- **Edge motion** — hold your finger in the edge band of the trackpad and the pointer (or the window / text selection you are dragging) keeps going. Works with click-drag, tap-drag and three-finger drag. A thumb resting on the edge to hold the click is ignored.
- **Drag-only mode** — optionally limit edge motion to while the button is held, so normal pointing is unaffected.
- **Adjustable** — edge band width and speed, applied instantly.
- **Extras** — custom pointer acceleration curve, 3/4-finger tap actions, smooth brightness keys, keyboard remapping. Each can be turned off independently.
- Lives in the menu bar, no Dock icon, can open at login.

## Requirements

- macOS 13 Ventura or later
- Xcode Command Line Tools (to build)
- Accessibility permission (to read pointer events and move the pointer)

## Download

Grab the latest `SmoothTouch-<version>.zip` from [Releases](https://github.com/Fly-Playgroud/smooth-touch/releases). The release notes explain how to open the un-notarized app and verify the SHA-256 checksum.

## Release

Push a `vX.Y.Z` tag. GitHub Actions builds a universal app with that version, then publishes the zip and its checksum as a GitHub Release. Every push to `main` and every pull request also gets built and localization-checked.

The tag is the source of truth for release versions. The version in `Resources/Info.plist` is only used for local and non-release CI builds, so bump it after a release to keep those in step.

```bash
git tag v1.1.0 && git push origin v1.1.0
```

## Build & install

```bash
./build.sh             # build for this Mac -> build/SmoothTouch.app
./build.sh --universal # Intel + Apple silicon
./build.sh --install   # build, copy to /Applications and launch
```

On first launch, allow **SmoothTouch** in System Settings → Privacy & Security → Accessibility. The app is ad-hoc signed, so after rebuilding you may need to toggle the permission off and on again.

## Recommended settings for edge motion

- Settings → Edge Motion: turn on **Only while dragging**.
- Turn off **Smooth Touch moves the pointer** (on by default) if you prefer macOS's own pointer feel and Tracking speed. Edge motion keeps working without it.
- Settings → Gestures: set **Tap with three fingers** to **Do nothing** if you use three-finger drag and get accidental Quick Look / Look Up.

## Notes

Smooth Touch reads raw touch positions through Apple's private `MultitouchSupport` framework, so a future macOS update may break it. It does not use the network and does not record touches or keystrokes.

## License

Apache License 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE).
