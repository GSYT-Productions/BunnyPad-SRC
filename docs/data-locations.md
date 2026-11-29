# Where BunnyPad stores things (C++ edition)

Everything lives in one folder on every OS: ~/.bunnypad (QDir::homePath()/.bunnypad, so %USERPROFILE%\.bunnypad on Windows). This matches the Python edition. No registry, AppData or ~/.config entries are used.

- Preferences: ~/.bunnypad/BunnyPad.conf (INI: language, font, theme mode, plugin trust pins, geometry)
- Active theme: ~/.bunnypad/assets/qss/stylesheet.qss, saved themes beside it as theme_*.qss
- Plugins: ~/.bunnypad/plugins/
- Recovery and session lock: ~/.bunnypad/recovery.json, session.lock

Set BUNNYPAD_HOME to use another folder (tests, portable use).

Migration: on first run, files from the old locations (~/.local/share/BunnyPad, its doubled BunnyPad/BunnyPad, and ~/.config/BunnyPad/BunnyPad.conf) are copied in once, never overwriting. Old files are left alone, and a .migrated marker stops it repeating. Windows registry settings from earlier builds are not migrated.

Reset theme: Customize Theme > Reset to install default (or in Preferences) deletes stylesheet.qss, turns off Follow system theme and regenerates the default. By hand, delete ~/.bunnypad/assets/qss/stylesheet.qss and the system_theme line in BunnyPad.conf.
