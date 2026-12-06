# Moyo

A native Mac app and screensaver that runs live Gray-Scott reaction-diffusion patterns in Metal: in a window, full screen, as a live wallpaper and as the screensaver.

**Status: being rebuilt from scratch.** The app opens, but the patterns are not in yet. The plan is in [`docs/BRIEF.md`](docs/BRIEF.md) and [`docs/STORIES.md`](docs/STORIES.md). The previous screensaver-only version is in the git history.

Requires macOS 26 or later on Apple Silicon (M1 or later).

## Build

Needs Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
./build.sh --open
```

Installs `~/Applications/Moyo.app`, signed with your Apple Development certificate if you have one, otherwise ad hoc.

## License

See [LICENSE](LICENSE).
