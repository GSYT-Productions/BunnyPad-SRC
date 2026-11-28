This is a local rewrite based on main 0611500. The Python applications and existing translation sources are unchanged. All development, toolchain installation, compilation and benchmarking happened on the net build host. Delivery is a new local cpp-rewrite branch, not a replacement of main and not a push.

One codebase builds as Qt6, Qt5.15 or Legacy Edition. The native Linux builds actually used Qt5.15.13 and Qt6.4.2. The Legacy configuration was also built and tested against installed Qt5.15.13 as a configuration-only check. That does not verify the Qt5.6 API ABI or a Windows build. The Qt5 code uses C++11, while Qt6 uses the C++17 required by its toolkit. Qt6 uses Core5Compat for QTextCodec.

The i686-w64-mingw32-g++ compiler completed CMake's Windows compiler probe, but cross configuration then failed because no Windows Qt5 SDK was installed. No Windows executable was produced. The official Qt5.6.3 MinGW 4.9.2 installer was found, but its roughly 1 GiB offline SDK was not installed in this pass. Actual Qt5.6 compilation, MinGW 4.9 compilation, XP execution and Windows 2000 Extended Kernel execution remain unverified. The Legacy flags request subsystem 5.1, not automatic XP compatibility for arbitrary toolchains.

Each of the three native configurations passed both CTest targets. Each run reports 14 QtTest core results and 8 UI results, including the QtTest initialization/cleanup results. There were zero failures or skips. Core coverage includes encodings/BOMs, invalid encodings, line endings, oversize/NUL rejection, atomic save failure, session persistence, translation fallback, QSS structure, trust hash changes, PE imports, ELF symbols and seasonal exit selection. UI coverage includes selection-aware and case-sensitive replacement, terminating self-containing/zero-width replacement, undo, UTF-16 open/save, recovery/recent files, missing/empty/bad QSS repair, floating toolbar repolish, plugin-directory symlink rejection and actual loading/action invocation of the hash-pinned sample plugin. All three configurations also passed offscreen application launch and safe-mode smoke tests.

Print/PDF code is compiled, not verified on a physical printer. Theme asset repair and fallback are exercised automatically, but every color-picker/native-dialog interaction has not been manually checked on every desktop. A complete XP deployment, Windows printer stack, Windows PE plugin loading and XP-native theme appearance still need testing. The scanner's PE behavior is tested using fixtures; the loaded sample integration is Linux ELF.

The reachable PyQt6 menu and startup features were ported, including print/PDF, file editing, go-to/date/font/wrap/status/toolbar, downloads/support/about/credits/system info, nested snails and cake/momentum eggs, original randomized About phrases, and April 11 / September 15 exit eggs. CharaROM is linked from About/Credits. H34TW4V3 is credited for the source encoding/line-ending design. Added persistent preferences, recent files, regex find/replace, line numbers, native plugins and live QSS customization.

Dead or superseded features were deliberately omitted. Unreachable FeatureNotReady/Gaster dialogs and unused implementation helpers are not ported. The broken threaded network update checker became a release-page action instead of background networking or downloading. Python-specific dependency/platform probing and recovery hex framing were replaced with Qt facilities and bounded atomic session JSON. The redundant ordinary exit-confirmation dialog was dropped; unsaved-save confirmation and the two dated exit eggs remain. Tabs, syntax highlighting, autoindentation and the Swift-only UI are not part of this pass. German/Spanish XML resources are converted empty fallback templates because their source TS translations were entirely unfinished; this is not a claim of translated UI.

Themes use QSS only. Installation and embedded defaults are never edited by the customizer. Each missing user asset is restored independently. The active file is the user's assets/qss/stylesheet.qss; empty, unreadable, oversized or malformed content falls back without overwriting the broken user copy. Reset copies the installation default. Color/font controls generate and update a marked QSS block, preview live, save the active user file, create a new user theme, or import/export QSS. Menubar rules moved into default QSS. FloatingWindow toolbar naming and explicit repolish are retained.

The plugin system is opt-in twice, globally and per binary hash. QPluginLoader metadata is inspected before loading. A versioned API 1.0 and embedded JSON manifest provide menu actions, text transformation and post-open/save hooks. A changed SHA-256 pin invalidates approval. Modules only come from the application-data plugins directory, not document directories or symbolic links. Unknown modules present their manifest, hash and heuristic PE/ELF findings before approval. Both the UI and README state that this is not a sandbox, manifests are self-reported, dependent libraries are not pinned and an absence of red flags is not proof of safety. Same-user races and obfuscated/dynamic behavior are not solved by an import scanner. --safe-mode bypasses native loading.

The comparison below uses three fresh processes and isolated settings per variant on the same AMD Hako Linux host, offscreen Qt with Fusion, and warm filesystem cache. Inputs are identical exact 1 MiB and 15 MiB files in UTF-8, UTF-16LE BOM and CRLF layouts. Every open/save byte roundtrip and replace result is asserted. The Python applications are their original main files at 0611500, imported by a harness that supplies dialog values and hides the window only when quitting. No replacement Python editor algorithm is substituted.

Native Qt runtimes were 5.15.13 and 6.4.2. The available Python wheels used Qt5.15.19 and Qt6.12.1 with Python3.12.3. Toolkit patch/minor differences and shared-host scheduling make this a practical application comparison, not a controlled language-only experiment. Legacy-config results use Qt5.15.13, not Qt5.6, and must not be read as XP performance.

| Measurement | Python Qt5 | Python Qt6 | C++ Qt5 | C++ Qt6 | Legacy config on Qt5.15 |
|---|---|---|---|---|---|
| First paint, ms | 245.82 | 210.28 | 164.85 | 106.26 | 278.47 |
| Idle RSS, MiB | 84.68 | 75.33 | 46.56 | 47.46 | 46.56 |
| Maximum process peak RSS, MiB | 230.62 | 222.33 | 310.80 | 305.55 | 310.80 |

All timings below are medians in milliseconds. Decode averages three detection/conversion calls per process before taking the across-process median. Find searches a known token near the start. Replace All changes sparse needle tokens to thread, including event processing. Opening includes GUI text/layout and event processing. Startup includes process/interpreter launch and imports through first editor paint, plus the next event-loop callback.

| Measurement | Python Qt5 | Python Qt6 | C++ Qt5 | C++ Qt6 | Legacy config on Qt5.15 |
|---|---|---|---|---|---|
| utf8, 1 MiB, decode, ms | 1.00 | 0.81 | 5.84 | 9.28 | 8.67 |
| utf8, 1 MiB, open, ms | 20.48 | 21.47 | 34.19 | 37.02 | 38.53 |
| utf8, 1 MiB, save, ms | 5.16 | 5.92 | 9.20 | 10.46 | 9.30 |
| utf8, 1 MiB, find, ms | 0.11 | 0.12 | 0.41 | 0.30 | 0.54 |
| utf8, 1 MiB, replace_all, ms | 12.46 | 12.11 | 8.10 | 8.85 | 11.78 |
| utf8, 15 MiB, decode, ms | 17.56 | 15.31 | 55.02 | 55.55 | 54.41 |
| utf8, 15 MiB, open, ms | 349.21 | 368.02 | 371.24 | 404.99 | 379.26 |
| utf8, 15 MiB, save, ms | 58.38 | 81.59 | 143.93 | 140.40 | 149.86 |
| utf8, 15 MiB, find, ms | 0.17 | 0.17 | 0.16 | 0.14 | 0.15 |
| utf8, 15 MiB, replace_all, ms | 148.36 | 127.15 | 48.14 | 50.38 | 51.07 |
| utf16, 1 MiB, decode, ms | 0.56 | 0.63 | 2.40 | 1.47 | 2.42 |
| utf16, 1 MiB, open, ms | 10.98 | 12.84 | 12.66 | 14.11 | 13.42 |
| utf16, 1 MiB, save, ms | 2.36 | 3.10 | 4.95 | 5.72 | 5.21 |
| utf16, 1 MiB, find, ms | 0.08 | 0.10 | 0.13 | 0.14 | 0.13 |
| utf16, 1 MiB, replace_all, ms | 7.86 | 7.88 | 6.52 | 7.43 | 6.31 |
| utf16, 15 MiB, decode, ms | 7.35 | 7.52 | 38.29 | 22.59 | 38.67 |
| utf16, 15 MiB, open, ms | 132.51 | 140.60 | 166.94 | 181.62 | 168.00 |
| utf16, 15 MiB, save, ms | 38.04 | 46.39 | 75.73 | 75.94 | 70.26 |
| utf16, 15 MiB, find, ms | 0.17 | 0.14 | 0.15 | 0.17 | 0.17 |
| utf16, 15 MiB, replace_all, ms | 73.61 | 65.51 | 20.48 | 19.28 | 20.36 |
| crlf, 1 MiB, decode, ms | 0.61 | 0.66 | 1.93 | 1.92 | 1.99 |
| crlf, 1 MiB, open, ms | 17.83 | 21.52 | 18.93 | 19.66 | 18.93 |
| crlf, 1 MiB, save, ms | 4.17 | 5.56 | 7.13 | 7.21 | 7.14 |
| crlf, 1 MiB, find, ms | 0.09 | 0.10 | 0.13 | 0.12 | 0.12 |
| crlf, 1 MiB, replace_all, ms | 12.66 | 12.31 | 7.23 | 7.79 | 6.47 |
| crlf, 15 MiB, decode, ms | 9.98 | 12.02 | 100.07 | 101.20 | 98.39 |
| crlf, 15 MiB, open, ms | 305.00 | 314.34 | 413.45 | 405.86 | 394.28 |
| crlf, 15 MiB, save, ms | 56.00 | 67.78 | 218.96 | 219.09 | 219.65 |
| crlf, 15 MiB, find, ms | 0.16 | 0.16 | 0.16 | 0.14 | 0.20 |
| crlf, 15 MiB, replace_all, ms | 143.69 | 128.26 | 61.30 | 50.56 | 47.63 |

RSS is measured from Linux /proc and getrusage. Peak RSS is cumulative within each process across the six input scenarios, not a fresh-process peak for each file. The full per-scenario loaded and peak RSS values are in median.csv. Allocator retention, undo history, decoded fixtures and verification buffers all influence the figures. They are not executable sizes or exact standalone document costs.

The results do not support claiming that C++ is faster or smaller in every situation. Native idle memory and replacement behavior improve, but native large-document peak memory can be higher, and the safer atomic-save path is slower than the Python direct-write path. QSaveFile's temporary-file commit and the Python direct write do not provide identical durability semantics. A full low-memory XP test is still needed. Very dense or expensive regex operations can consume substantial GUI-thread time and memory. These are Linux observations only.

Raw measurements, medians, stderr logs and machine/toolkit metadata are checked into bench/results. The harness is bench/run.py, Python instrumentation is bench/python_app.py, and native instrumentation is cpp/bench_native.cpp. Re-running the harness replaces the result files. The README gives build and benchmark instructions.

The implementation commits preceding this report are recorded below. All use Kat <kat@chararom.xyz>. A final documentation/results commit contains this report and refreshed benchmark measurements.

6ada40f Add portable text, atomic recovery and plugin inspection core

fe94996 Implement one Qt Widgets editor across Qt6, Qt5 and Legacy editions

cb82a53 Restore per-user QSS assets and add live stylesheet customization

33c00b1 Test editor integration and benchmark native editions against both Python apps

189e728 Release stale document snapshots after open, save and recovery

2b3e1e1 Handle safe-mode as an option rather than a document path
