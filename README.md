# ❄ Snowfall

**Quiet, lightweight snow for your Windows desktop.**

Snow drifts down over your screen, settles on the tops of your windows and along the taskbar, slides off when you drag a window, and scatters when you shake one. It never gets in the way: clicks pass straight through, it stays out of screenshots, and it steps aside for full-screen games and video.

[**Download the latest release →**](https://github.com/adrenalin-42/snowfall/releases/latest)

Windows 10 (version 2004 or later) or Windows 11, 64-bit.

![Christmas lights along the top of the screen, Santa's sleigh in the sky, a yeti and a snowman in Santa hats, and a decorated tree in the snow](docs/images/christmas.png)

*A test scene drawn with Snowfall's own engine and shaders.*

---

## Features

- **Snow that settles.** Drifts build up on window tops and the taskbar, round off at window corners, and melt away slowly when the snowfall stops.
- **Weather to taste.** Light or heavy snow, light or strong wind from either side, adjustable opacity, and a choice of which monitors get snow.
- **Snow play.** Roll snowballs out of a drift with the mouse and throw them, stack three into a snowman, and watch the occasional snowplough or yeti come by.
- **Christmas decorations.** From December to 7 January, lights twinkle along the top of the screen, a tree stands on the taskbar, snowmen and the yeti wear Santa hats, and Santa flies by now and then. Your windows stay in front of the lights and the tree. Keep them up all year, or turn them off, under **Appearance**.
- **Out of the way.** Click-through, hidden from screenshots and screen recordings, and faded out while a full-screen app is in front. You can also keep the snow behind your windows, on the wallpaper only.
- **Light on resources.** It draws on the GPU, slows down when the snow is calm, and stops entirely while the screen is locked. On battery it runs at half strength, or pauses if you prefer.
- **English and Russian**, following your Windows language.

## Install

From the [Releases page](https://github.com/adrenalin-42/snowfall/releases/latest), pick one:

| File | What it does |
|---|---|
| `Snowfall-Setup.exe` | Installs for your user account, without administrator rights, adds a Start-menu shortcut and starts Snowfall. Uninstall from **Settings → Apps**, which also removes its settings. |
| `Snowfall.exe` | The same app as a single portable file. Run it from anywhere. |

The files are not code-signed, so Windows SmartScreen may warn you the first time. Choose **More info → Run anyway**.

## Using Snowfall

Snowfall lives in the notification area. **Click** the snowflake icon to open its settings, or **right-click** it for a quick menu. Settings are saved for your user account, and Snowfall starts with Windows unless you turn off **Open at login**.

## Privacy

Snowfall makes no network requests on its own. It only checks GitHub for a newer version when you click **Check for updates**, or once a day if you turn on **Check for updates automatically**. Either way, it never downloads or installs anything by itself. Its log stays on your computer, in `%LOCALAPPDATA%\Snowfall`.

## Building from source

You need [Rust](https://rustup.rs) with the MSVC toolchain and the Visual Studio C++ Build Tools.

```sh
cargo build --release --locked
cargo test --release --locked
```

The app is written to `target\release\Snowfall.exe`. To build the installer as well, install [Inno Setup 6](https://jrsoftware.org/isinfo.php) and run:

```sh
iscc /DVersion=0.2.0 installer\Snowfall.iss
```

The installer is written to `dist\Snowfall-Setup.exe`.

## Releasing

Set the version in `windows/Cargo.toml`, then push `main` to the `release` branch, or push a matching tag such as `v0.1.0`. The release workflow builds and tests Snowfall on Windows, builds the installer, and publishes both files as a GitHub Release. A version with a pre-release part, such as `0.2.0-beta.1`, is published as a pre-release. A version that has already been released is not published again.

## Development

`cargo test` runs the snow engine's headless tests and the app's own. Behaviour that only a real desktop can show is covered by the [manual QA checklist](docs/qa-checklist.md). To check CPU and memory use, run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\measure.ps1
```

This runs the release build for a minute and fails if it uses more than 5% of one CPU core or 80 MB of memory. The names used for the snow and its places are defined in [GLOSSARY.md](GLOSSARY.md), and design decisions are recorded in [docs/adr](docs/adr).

## Licence and credits

Snowfall is available under your choice of the [MIT licence](LICENSE-MIT) or the [Apache License 2.0](LICENSE-APACHE).

It is a fork of [Snowfall by dsahakyan15](https://github.com/dsahakyan15/snowfall), which began as a fork of [Snowhush](https://github.com/mbezruchko/Snowhush) v0.6.1 (MIT). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
