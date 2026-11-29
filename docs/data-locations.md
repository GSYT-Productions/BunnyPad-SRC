# Where BunnyPad stores things (C++ edition)

On Linux (other platforms use their Qt standard locations):

- Preferences: ~/.config/BunnyPad/BunnyPad.conf (language, font, theme mode, plugin trust pins, window geometry).
- User data: ~/.local/share/BunnyPad/ (assets, plugins, recovery files).
- Active theme: ~/.local/share/BunnyPad/assets/qss/stylesheet.qss. Saved themes sit beside it as theme_*.qss.
- Plugins: ~/.local/share/BunnyPad/plugins/.

~/.bunnypad is NOT used by the C++ edition. Only the old PyQt version stores data there, so deleting it does not reset the C++ theme.

Resetting the theme: Customize Theme > Reset to install default (also in Preferences) deletes the user stylesheet.qss, turns off Follow system theme, and regenerates the stylesheet from the pristine install copy. To reset by hand, delete stylesheet.qss and remove system_theme from BunnyPad.conf, then restart.
