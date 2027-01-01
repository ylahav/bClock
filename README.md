# bClock

A minimalist desktop clock for Windows, macOS and Linux: an analog or digital
clock that sizes its window to fit, a stopwatch, a countdown timer, world
clocks, and alarms. On Windows, alarms ring even when the app is closed.

Built with Flutter and the [Plinth](https://pub.dev/packages/plinth_components)
UI kit.

| Light | Dark |
|---|---|
| ![bClock in light theme, analog and digital clock](docs/screenshots/clock-light.png) | ![bClock in dark theme, analog and digital clock](docs/screenshots/clock-dark.png) |

## Download

Get the installer for your system from
[bonimba.co.il/files/bclock](https://bonimba.co.il/files/bclock). The same
files are attached to each
[GitHub release](https://github.com/ylahav/bClock/releases); releases up to
1.2.2 have the Windows installer only.

| System | File | Install |
|---|---|---|
| Windows 10 or 11 | `bClock-<version>-windows-x64-setup.exe` | Run it. Installs for the current user, without an admin prompt. |
| macOS 12 or later | `bClock-<version>-macos.dmg` | Open it and drag bClock to Applications. |
| Ubuntu 24.04 or later, Debian 13 or later (x64) | `bClock-<version>-linux-amd64.deb` | `sudo apt install ./bClock-<version>-linux-amd64.deb` |
| Fedora (x64) | `bClock-<version>-linux-x86_64.rpm` | `sudo dnf install ./bClock-<version>-linux-x86_64.rpm` |

The installers aren't code-signed yet, so the first launch needs a
confirmation:

- **Windows:** SmartScreen warns about an unknown publisher. Choose
  **More info**, then **Run anyway**.
- **macOS:** open bClock once and close the warning, then choose
  **Open Anyway** in **System Settings → Privacy & Security**.

On macOS and Linux, alarms and the timer ring only while bClock is running,
which includes when it is hidden in the menu bar or tray.

## Features

- **Clock** — analog, digital, or both stacked, in three sizes. The window
  resizes itself to fit the clock, and the controls and bottom navigation can be
  collapsed for a bare clock face. Optional *always on top*.
- **Mini mode** — shrinks bClock to a small clock with no title bar that
  stays on top of other windows. Drag it anywhere; double-click to return.
- **Stopwatch** — with laps (fastest and slowest highlighted). A running
  stopwatch keeps counting while the app is closed.
- **Timer** — a countdown with presets (1 to 45 minutes), a custom value in
  hours, minutes and seconds (tap the time, or *Custom…*), and ±1 minute. Like
  the stopwatch it survives the app closing, and it rings even when bClock
  isn't running, the same way alarms do.
- **Meeting planner** — in World clocks, a time slider previews every city at
  a chosen time today and highlights the ones in working hours (9:00 to
  18:00 there).
- **World clocks** — pick cities from a list of 39; times are DST-aware and show
  the local zone abbreviation (EST/EDT, CET/CEST…). Shown as analog, digital, or
  both.
- **Alarms** — repeat on chosen weekdays or fire once, with a label, a 5-minute
  snooze, and a looping sound. An alarm nobody answers stops after a minute
  and rings again (3 more times, 5 minutes apart, both configurable), then
  leaves a "Missed alarm" notification. A ringing alarm or timer also shows a Windows
  notification, so it's seen behind other windows; Snooze, +1 min and Dismiss
  work from the notification too. They also fire when bClock isn't running (see
  [How alarms work](#how-alarms-work)).
- **Alarm sound** — three built-in sounds (Beeps, Chime, Soft pulse) or your
  own WAV, MP3 or M4A file, with a volume setting and an option to start
  quietly and rise to full volume over 30 seconds. Applies to alarms and the
  timer.
- **Hourly chime** — an optional short bell at the top of each hour, between
  hours you choose (8:00 to 22:00 by default), while bClock is running.
- **Tray** — closing the window hides bClock in the system tray, so alarms,
  snooze, the timer and the stopwatch keep running. Click the tray icon to
  show it; right-click to quit. Can be turned off in Settings.
- **New versions** — once a day bClock asks bonimba.co.il whether a newer
  version is out, and shows a small notice with a link to the download page. It
  sends nothing about you or your computer, never installs anything by itself,
  and can be turned off in Settings. The Microsoft Store build leaves updates
  to the Store.
- **Languages** — English, Spanish, French and Hebrew (right-to-left), or follow
  the Windows language.
- **Light and dark themes**, and a configurable first day of the week (Sunday or
  Monday).

All settings are remembered between runs.

## Requirements

To build bClock you need [Flutter](https://docs.flutter.dev/get-started/install)
(stable channel; developed on 3.47), plus:

- **Windows:** the **Desktop development with C++** workload of Visual Studio.
- **macOS:** Xcode.
- **Linux:** the packages listed under *Install build dependencies* in
  [`installers.yml`](.github/workflows/installers.yml).

## Getting started

```sh
flutter pub get
flutter run -d windows   # or macos, linux
```

| Task | Command |
|---|---|
| Static analysis | `flutter analyze` |
| Tests | `flutter test` |
| Release build | `flutter build windows --release` (or `macos`, `linux`) |
| Windows installer (`setup.exe`) | `.\installer\build.ps1` |
| macOS installer (`.dmg`) | `./installer/build_dmg.sh` |
| Linux installers (`.deb`, `.rpm`) | `./installer/build_deb.sh`, `./installer/build_rpm.sh` |

The Windows release build lands in `build\windows\x64\runner\Release\`, and
every installer in `dist/`, which git ignores and which keeps older versions. Each installer has to be built on its
own system. CI builds and test-installs them all on every push to `main`
(artifacts `bclock-setup-<sha>`, `bclock-dmg-<sha>`, `bclock-deb-<sha>` and
`bclock-rpm-<sha>`).

**Windows installer.** [`installer/bclock.iss`](installer/bclock.iss)
packages the release build with [Inno Setup 6](https://jrsoftware.org/isinfo.php)
into `dist\bClock-<version>-windows-x64-setup.exe`.
[`installer/build.ps1`](installer/build.ps1) does it in one step: it runs the
release build, then compiles the installer with the version from
`pubspec.yaml` (`-SkipBuild` reuses an existing build). It installs per user without an admin
prompt, adds a Start menu entry, and its uninstaller also removes the alarm
scheduled tasks. Unsigned, so SmartScreen warns about an unknown publisher.

**macOS installer.** [`installer/build_dmg.sh`](installer/build_dmg.sh) puts
the app, for both Apple silicon and Intel, in a disk image next to an
Applications shortcut. It is only ad-hoc signed; opening without a warning
needs an Apple Developer ID and notarization.

**Linux installers.** [`installer/build_deb.sh`](installer/build_deb.sh) and
[`installer/build_rpm.sh`](installer/build_rpm.sh) package the app with a menu
entry and icons. The packages need at least the library versions of the
system they were built on, so CI builds both on Ubuntu 24.04. All the shell
scripts take `--skip-build` to reuse an existing build.

**Microsoft Store package (MSIX).** `dart run msix:create --store` builds
`bclock.msix` for upload to Partner Center; the Store signs it, which is how
bClock gets a signed install without buying a certificate. `msix_config:` in
`pubspec.yaml` holds the package settings; its `identity_name`, `publisher`
and `publisher_display_name` must match the Store's *Product identity* page
(they are placeholders until the app is registered there). The `setup.exe`
above stays the download for GitHub releases.

**Releasing.** Set `version:` in `pubspec.yaml` and `appVersion` in
`lib/app_version.dart` (a test compares them), then tag that commit
`v<version>` and push the tag. The release workflow checks that the tag
matches the pubspec, builds the installers, and publishes a GitHub
Release with them attached. A test build takes a suffix, such as
`1.3.0-rc.1`, and is published as a pre-release.

## How alarms work

Alarms fire through two independent paths:

1. **While bClock is running**, it checks the alarm list every 10 seconds and
   shows the alarm popup.
2. **While bClock is closed** (Windows only), each enabled alarm is also registered as a
   Windows scheduled task named `bClock_alarm_<id>`, which launches
   `bclock.exe --fire <id>`. The tasks are re-synced every time an alarm is
   added, edited, toggled or deleted.

If bClock is already open when a task fires, the launch is handed to the
running window instead of starting a second copy.

The `setup.exe` uninstaller removes the tasks. To remove them by hand:

```powershell
Get-ScheduledTask -TaskName 'bClock_alarm_*' | Unregister-ScheduledTask -Confirm:$false
```

The Store (MSIX) build registers the same tasks, but they start bClock
through its app execution alias,
`%LOCALAPPDATA%\Microsoft\WindowsApps\bclock.exe`: a packaged app's own exe
sits in a protected folder whose path changes with every update.
Uninstalling the Store build can't remove its tasks (an MSIX runs nothing on
uninstall); they then fail harmlessly.

If Windows doesn't accept the tasks, the Alarm tab says so, with a *Try again*
button: until it works, alarms only ring while bClock is running (which,
with the tray, includes after you close the window).

### Known limitations

- Alarms fire while bClock is closed only when the user is **logged in**
  (the scheduled tasks use the default trigger settings).
- The tasks ask Windows to **wake the PC from sleep**, which only works when
  the power plan's "Allow wake timers" option is on. It is often off on
  battery: check *Power Options → Change advanced power settings → Sleep →
  Allow wake timers*.

## Project layout

```
lib/
  main.dart               App entry, --fire handling, tab shell
  providers/              AppProvider: all settings, persisted
  screens/                Clock, Stopwatch, Timer, World, Alarms, Settings
  services/               AlarmService (firing, snooze), TimerService and
                          AlarmScheduler (Windows tasks for both)
                          (Windows scheduled tasks)
  models/                 AlarmModel, WorldCity
  widgets/                AnalogClock, DigitalClock
  theme/                  Plinth theme and brand colour
  l10n/                   Translations (.arb) and generated localizations
test/                     Widget tests
windows/, macos/, linux/  Platform runners
installer/                Installer scripts for each platform
```

State lives in a single `AppProvider` (`provider` package) and is saved to
`SharedPreferences`.

## Translations

Strings live in `lib/l10n/app_<lang>.arb`, with English (`app_en.arb`) as the
template. To add a language:

1. Copy `app_en.arb` to `app_<code>.arb`, set `"@@locale"`, and translate the
   values (the `@`-prefixed entries are metadata — don't copy them).
2. Run `flutter gen-l10n` (it also runs as part of `flutter run`/`build`).
3. Add the language to the picker list in
   `lib/screens/settings_screen.dart`.

## License

[MIT](LICENSE). That includes the bundled assets: the alarm sounds and the
icons are original, generated by [`tools/make_assets.py`](tools/make_assets.py)
(`python tools/make_assets.py`, needs Pillow), not taken from anywhere else.
