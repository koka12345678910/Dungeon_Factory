# Android build

**0.3.1: no APK yet.** The preset is ready (versionName 0.3.1, code 6), but the SDK packages Godot 4.8 needs
are not installed on this PC, and stand-in packages are no longer used. Install them (below), then export.

Last APK, version 0.2.1 (2026-12-16; it still has the layout bug fixed in 0.2.2): **debug APK built** — `build/android/DungeonFactory-0.2.1-debug.apk`
(58 MB, not committed). **Never run on a phone or emulator.**

Checked on the PC: `apksigner verify` passes (v2 + v3, debug certificate); `aapt dump badging`
shows `com.dungeonfactory.prototype`, versionCode 3, versionName 0.2.1, minSdk 24, targetSdk 36,
arm64-v8a + armeabi-v7a, portrait, no permissions; the files unpacked from the APK start in desktop
Godot with no errors in both languages.

## Tool versions used

| Tool | Version |
|---|---|
| Godot | 4.8.stable.steam.6b1d9928d, export templates 4.8.stable |
| JDK | Microsoft OpenJDK 17.0.14 (`C:\Program Files (x86)\Android\openjdk\jdk-17.0.14`) |
| Android SDK | `C:\Program Files (x86)\Android\android-sdk` |
| apksigner | from build-tools 35.0.0 |
| platform-tools (adb) | 34.0.5 |
| SDK platforms installed | android-34, android-35 |

An earlier version of this file said the SDK and JDK 17 were missing. That was wrong: they are in
`C:\Program Files (x86)\Android\`, but the editor settings point elsewhere.

**Godot 4.8 asks for newer SDK packages** than the installed ones (build-tools 36.1.0,
platforms/android-36, cmdline-tools/latest). This APK was built by a throwaway copy of the editor
pointed at a temporary SDK folder that holds the 35.0.0 apksigner under the name 36.1.0 and two
empty folders for the others. That was a one-off for 0.2.1. **Do not repeat it: build 0.3.0 and later only
with the real packages installed.** Your own editor settings were not changed.

## Preset (`export_presets.cfg`, preset "Android")

| Setting | Value | Why |
|---|---|---|
| Gradle build | off | uses the prebuilt templates, no Android Studio project needed |
| Architectures | arm64-v8a, armeabi-v7a | real phones; x86 off |
| Package | `com.dungeonfactory.prototype` | **change to your own id before any store upload** |
| Version | code 6, name 0.3.1 | bump `version/code` for every build sent to testers |
| Icons | `assets/branding/app_icon_192.png`, adaptive 432 fg/bg | from the art pack |
| Immersive mode | on | full screen; HUD uses the safe area for notches |
| Permissions | none | no network, no ads, no SDKs |
| Excluded | tests/, tools/, docs/, *.md | `art_source/` is never imported (.gdignore) |

Project settings that matter on Android: portrait (`display/window/handheld/orientation=1`),
GL Compatibility, `import_etc2_astc=true` (export fails without it), `quit_on_go_back=false`
(Back closes a panel first), `emulate_mouse_from_touch=true`, `emulate_touch_from_mouse=false`.

## Building it yourself (Windows, one-time setup)

1. Install the packages Godot 4.8 wants (accept the licences when asked; run as administrator,
   the SDK is under Program Files):
   ```powershell
   & "C:\Program Files (x86)\Android\android-sdk\cmdline-tools\12.0\bin\sdkmanager.bat" "build-tools;36.1.0" "platforms;android-36" "cmdline-tools;latest"
   ```
2. **Godot → Editor → Editor Settings → Export → Android**:
   - Java SDK Path = `C:\Program Files (x86)\Android\openjdk\jdk-17.0.14`
   - Android SDK Path = `C:\Program Files (x86)\Android\android-sdk`
3. **Project → Export → Android** → Export Project → "Export With Debug" →
   `build/android/DungeonFactory-0.3.1-debug.apk`.
4. Phone: enable Developer options + USB debugging, then `adb install -r <apk>`.

The debug key used for the existing APK is `build/keystore/debug.keystore` (standard Android debug
alias and password, not committed). A build signed with a different key cannot be installed over it:
uninstall first, which deletes the save. To keep the same key, set it as "Debug Keystore" in the
editor settings.

Release builds need your own keystore (`keytool -genkeypair ...`) set in the preset's
`keystore/release*` fields; never commit it or its password.

## Device checklist (to do on a real phone)

| Check | How | Expected |
|---|---|---|
| Install and start | `adb install -r <apk>` | logo, then the factory |
| Portrait | rotate the phone | stays portrait |
| Renderer | logcat `OpenGL API` line | OpenGL ES 3.0 |
| Touch | tutorial and 20 sorts; tap fast on items and bins | each tap acts once, no double select |
| Safe area | notch / punch hole and gesture bar | gold and buttons fully visible |
| Back button | open a panel, press Back twice | first closes the panel, second leaves |
| Language | phone in Russian, then in another language | Russian, then English; switch in settings is kept |
| Sound | play; sell many items; toggle Sound off, restart | comfortable volume, no crackle; stays off |
| Pause/resume | home button mid-game, wait, come back | continues, gold kept, app_paused + app_resumed logged |
| Saving | swipe the app away from recents, reopen | machines, gold, order progress restored |
| Factory position | buy each machine, open every menu | the factory never moves, the trading station stays visible |
| Second floor | open it, switch floors, leave it for a minute | floor 1 keeps earning, materials on floor 2 are still there |
| Long lists | scroll Orders and Upgrades with a finger that starts on a button | the list scrolls, nothing is bought by accident |
| Update | install over a 0.2.1 build signed with the same key | progress is kept (migration) |
| Export | settings → Playtest results → Copy, paste somewhere | JSON lines; also try `tools\pull_analytics.ps1` |
| Performance | Godot remote debugger → Monitors with automation on | 60 FPS on a mid-range phone |

Desktop proxy measured in 0.2 with `tools/perf_report.gd` (540×960, full automation): 60 FPS
vsync-locked (avg 16.6 ms, worst 20 ms), max 73 draw calls. It says nothing definitive about phones.
