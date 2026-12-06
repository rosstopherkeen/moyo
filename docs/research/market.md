# Market: Mac screensaver and live-wallpaper apps

Research for Moyo. Done 2026-12-06.
[V] verified in a source, [K] from knowledge, [U] unverified, test first.

Question: what makes the best screensaver and live-wallpaper app on the Mac, and what goes in Moyo's version one?

## Findings

| App | Price | Min macOS / Apple Silicon | Ships as | Headline features | Maintained |
| --- | --- | --- | --- | --- | --- |
| Aerial 4 | Free, open source | macOS 26 (4.0.16 for 15); AS + Intel [V](https://aerialscreensaver.github.io) | .saver + wallpaper + menu bar; installs saver from the app [V](https://github.com/JohnCoates/Aerial/releases) | Clock/weather overlays, display modes, own videos, pauses on heat / Low Power / camera [V] | Yes [V] |
| Backdrop 3 (Cindori) | $1.99/mo, $14.99/yr, $29.99 lifetime [V](https://cindori.com/backdrop) | macOS 15+, AS only; interactive scenes need 26 [V] | App | Video + Rive wallpapers, per-display, Lock Screen, pauses in full screen and on battery [V] | Yes, v3.0 Nov 2026 [V](https://cindori.com/news/announcements) |
| Plash | Free [V](https://sindresorhus.com/plash) | macOS 26.4+ [V] | Menu bar app | Website as wallpaper, CSS/JS, pauses on battery, Shortcuts [V] | Yes, 2.17.5 Nov 2026 [V] |
| iWallpaper | Paid per wallpaper [V](https://apps.apple.com/us/app/id1552826194) | [U] | App | Video wallpapers [V] | [U] |
| Fliqlo | Free on Mac [V](https://fliqlo.com) | macOS 14+ [V] | 2.x menu bar app; 1.9.5 kept as .saver [V](https://fliqlo.com/changelog.txt) | Flip clock, all displays, hot corners, shortcut, lock on end [V] | Yes [V] |
| Brooklyn | Free | 10.11+ [V](https://github.com/pedrommcarrasco/Brooklyn) | .saver | Animated Apple logos [V] | No [V] |
| Padbury Clock | Free | Old; Revived fork [V](https://github.com/Kamik423/Padbury-Clock-Revived) | .saver | Minimal clock [V] | No [U] |
| Reactive Wallpaper | One-time, price not listed [V](https://www.producthunt.com/products/reactive-wallpaper) | [U] | App | ~45 to 50 Metal shaders, mouse-reactive, multi-display, pauses when covered or on battery [V] | Launched 2026 [V] |

- No polished app does live, tweakable generative simulation across saver + wallpaper + viewer. Reactive Wallpaper is the closest (fixed shader library, no screensaver) [V].
- Fliqlo 2.0 left `.saver` for a menu bar app with its own idle triggers, because the saver host kept breaking [V](https://fliqlo.com/changelog.txt).

## Likes and dislikes

| App | People like | People dislike | Sources |
| --- | --- | --- | --- |
| Aerial | Apple TV aerials on the Mac; display modes (Independent, Cloned, Mirrored, Spanned); separate pause switches (battery, heat, Low Power, camera, desktop 60% covered); one switch for wallpaper on every display and Space; free | Blank or mixed screens on 2+ monitors (#1305); black screens and duplicate savers on Tahoe (#1396, #1359); settings don't apply while legacyScreenSaver lingers; cache grows to 100+ GB; macOS 15 left on old version | [repo](https://github.com/AerialScreensaver/Aerial), [FAQ](https://aerialscreensaver.github.io/faq), [#1305](https://github.com/JohnCoates/Aerial/issues/1305), [#1396](https://github.com/JohnCoates/Aerial/issues/1396) |
| Brooklyn | Many logo animations; loop count, shuffle; offline; Homebrew install | Unmaintained; Gatekeeper blocks it (Terminal fix); options don't reach running saver [U] | [README](https://raw.githubusercontent.com/pedrommcarrasco/Brooklyn/master/README.md) |
| Fliqlo | Iconic look; 12/24 h, dimming, main or all displays; 2.x hot corners, shortcut, login item, lock on end; free | Broke on almost every macOS release; multi-display removed then restored; legacyScreenSaver didn't quit; 2.x not in Screen Saver settings | [changelog](https://fliqlo.com/changelog.txt) |
| Padbury Clock | Minimal design; 12/24 h, night mode; Revived adds fonts, main-screen-only, light/dark | Original abandoned; running saver ignores saved settings (#12); legacyScreenSaver CPU (#13); multi-monitor failures since 13.3 (#9) | [Revived issues](https://github.com/Kamik423/Padbury-Clock-Revived/issues) |
| Plash | Any website as wallpaper; Browsing Mode, favourites, auto-reload; off on battery; small, clicks pass to icons | Only one display (top complaint, #2); no per-Space wallpaper; no pause shortcut (#154); reload on wake (#127); wrong wallpaper in Mission Control (#182) | [App Store](https://apps.apple.com/us/app/plash/id1494023538), [issues](https://github.com/sindresorhus/Plash/issues) |
| Backdrop | Per-display or same on all; pauses in full screen, on battery, Low Power; Lock Screen; native feel | Subscription; watermark on free tier; CPU claim is vendor-only; Spaces / covered-desktop pausing not mentioned [U] | [site](https://cindori.com/backdrop), [performance](https://cindori.com/how-to/live-wallpapers-mac-performance) |
| iWallpaper | Plug and play; attractive art | Pay per wallpaper to remove watermark; poor search; blurry on 16:10 and ultrawide; no performance modes, no pause in full screen | [App Store](https://apps.apple.com/us/app/id1552826194) |

Patterns:
- Must have (likes that repeat): pause rules (battery, Low Power, heat, full screen, covered desktop); per-display control; one switch for all Spaces; settings that apply right away; free or one-time price.
- Our chance (dislikes that repeat): saver breakage on every macOS release; multi-monitor bugs; settings that don't reach the running saver; battery fear with no real numbers; watermarks and subscriptions.

Note: Reddit and Mac App Store reviews for the saver apps were mostly unreachable; likes lean on project pages.

## Feature matrix

| Feature | Aerial | Backdrop | Plash | Fliqlo | Version one? |
| --- | --- | --- | --- | --- | --- |
| Screensaver (.saver) | Yes | No | No | 1.9.5 only | Yes (asked for) |
| Live wallpaper | Yes | Yes | Yes | No | Yes (asked for) |
| Window / full-screen viewer | No | No | No | Yes (2.x) | Yes (asked for) |
| Menu bar item | Yes | [U] | Yes | Yes | Yes (asked for) |
| Per-display control | Yes | Yes | No | Main / all | Yes |
| All Spaces | Yes | [U] | No per-Space | n/a | Yes |
| Pause on battery / Low Power | Yes | Yes | Battery | No | Yes |
| Pause on heat | Yes | No | No | No | Yes |
| Pause when covered / full screen | Yes (threshold) | Full screen | No | n/a | Yes |
| Clock overlay | Yes | No | No | Yes | Yes (Digital + Analog templates) |
| App's own idle trigger / hot corner | No | No | No | Yes | No: follow macOS settings, link to them |
| Lock screen when it ends | No | No | No | Yes | Follow macOS password setting (proposed) |
| Launch at login | [K] yes | [U] | [K] yes | Yes | Yes |
| Shortcuts / scripting | No | No | Yes | No | Later |
| Lock Screen wallpaper | No | Yes | No | No | Later |

## Decisions

Agreed with the user on 2026-12-06 unless marked proposed.

1. Pause rules in version one: battery, Low Power Mode, heat, full-screen app, desktop covered past a threshold, screen asleep or locked. Because every maintained competitor has them and battery fear is the top reason people skip live wallpaper [V]. Planned test: measure Moyo's energy in Activity Monitor on battery before claiming numbers [U]. (Proposed.)
2. Per-display control (main only, all, or one template per screen) and one switch for all Spaces. Because multi-display is the top complaint across all four saver apps and Plash [V]. (Proposed.)
3. The app is the main product; the screensaver is a thin second surface. Because the saver host breaks every release and Fliqlo and Aerial both moved weight into an app [V]. See [platform.md](platform.md).
4. Idle time and hot corners follow macOS. Moyo keeps no copy of these settings: the app shows the current values and opens the matching System Settings page (Lock Screen for idle time, Desktop & Dock for Hot Corners), the same as other screensavers.
5. Moyo is open source on GitHub, free, no watermark. No paid Apple Developer account: builds are signed with a free Apple Development certificate (or ad hoc), and the README explains the one-time "Open Anyway" step for people who download it.
6. Minimum macOS 26, Apple Silicon only. Every Apple Silicon Mac back to M1 can run macOS 26, and Aerial 4, Plash and bama all target it.

## Open questions

- Lock the screen when the app's full-screen view ends? Proposed answer: no, follow the system's own "require password" setting.
