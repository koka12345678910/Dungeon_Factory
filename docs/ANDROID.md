# Android build

Status (checked 2026-12-14 on the dev PC): **no APK has been built yet.** Export templates for
Godot 4.8.stable are installed, but the Android SDK and a JDK 17 are missing. A test export with the
preset below stopped with exactly these errors:

- debug keystore not configured (Godot creates it once a JDK is set);
- invalid Java SDK path in Editor Settings (only Java 8 is installed, Godot 4 needs JDK 17);
- Android SDK package `platform-tools` not found (`%LOCALAPPDATA%\Android\Sdk` does not exist).

## Preset (`export_presets.cfg`, preset "Android")

| Setting | Value | Why |
|---|---|---|
| Gradle build | off | uses the installed prebuilt templates, no Android Studio project needed |
| Architectures | arm64-v8a, armeabi-v7a | real phones; x86 off |
| Package | `com.dungeonfactory.prototype` | **change to your own id before any store upload** |
| Version | code 2, name 0.2.0 | bump `version/code` for every build sent to testers |
| Icons | `assets/branding/app_icon_192.png`, adaptive 432 fg/bg | from the art pack |
| Immersive mode | on | full screen; HUD uses the safe area for notches |
| Permissions | none | no network, no ads, no SDKs |
| Excluded | tests/, tools/, docs/, *.md | `art_source/` is never imported (.gdignore) |

Project settings that matter on Android: portrait (`display/window/handheld/orientation=1`),
GL Compatibility for desktop and mobile, `emulate_mouse_from_touch=true`,
`emulate_touch_from_mouse=false`, boot splash = logo on dark background.

## One-time setup (Windows)

1. **JDK 17** — install e.g. Eclipse Temurin 17 (https://adoptium.net, "JDK 17 LTS", Windows x64 .msi).
2. **Android SDK** — either install Android Studio and use SDK Manager, or command-line tools only
   (https://developer.android.com/studio#command-line-tools-only), unpacked to
   `%LOCALAPPDATA%\Android\Sdk\cmdline-tools\latest\`. Then in a terminal:
   ```powershell
   & "$env:LOCALAPPDATA\Android\Sdk\cmdline-tools\latest\bin\sdkmanager.bat" "platform-tools" "build-tools;35.0.1" "platforms;android-35"
   ```
   (Accept the licences when asked. Godot 4.8's export dialog tells you if it wants another
   build-tools/platform version.)
3. **Godot → Editor → Editor Settings → Export → Android**:
   - Java SDK Path = the JDK 17 folder (e.g. `C:\Program Files\Eclipse Adoptium\jdk-17...`);
   - Android SDK Path = `C:\Users\<you>\AppData\Local\Android\Sdk`.
   Restart the editor; it then generates the debug keystore itself.
4. **Project → Export → Android**: the preset should show no red errors. Export Project → "Export
   With Debug" → `build/android/DungeonFactory-0.2.0-debug.apk`.
   CLI equivalent: `godot --headless --path . --export-debug "Android" build/android/DungeonFactory-0.2.0-debug.apk`
5. Phone: enable Developer options + USB debugging, then `adb install -r build/android/...apk`, or use
   the editor's one-click deploy (Android icon in the top-right).

Release builds need your own keystore (`keytool -genkeypair ...`) set in the preset's
`keystore/release*` fields; never commit it or its password.

## Device checklist (to do on a real phone)

| Check | How | Expected |
|---|---|---|
| Portrait | rotate the phone | stays portrait |
| GL Compatibility | Godot remote debugger / logcat `OpenGL API` line | OpenGL ES 3.0 renderer |
| Touch | play the tutorial and 20 sorts; tap fast on items and bins | each tap acts once, no double select |
| Safe area | phone with notch / punch hole and gesture bar | gold and buttons fully visible, field not under the bars |
| Pause/resume | home button mid-game, wait, come back | game continues, gold not lost, analytics has session_ended + session_started(resume) |
| Saving | swipe the app away from recents, reopen | machines, gold, order progress restored |
| Performance | remote debugger → Monitors with automation running | 60 FPS on a mid-range phone, ~70 draw calls |

Desktop proxy measured with `tools/perf_report.gd` (540×960 window, full automation, upgrade bought):
60 FPS vsync-locked (avg 16.6 ms, worst 20 ms), max 73 draw calls/frame, 62 nodes, ~22 MB video memory.
This says nothing definitive about phones; measure on the device.
