BunnyPad now has one native Qt Widgets codebase. The Qt6 edition follows the installed Qt6 toolchain, the regular Qt5 edition requires Qt5.15, and Legacy Edition targets the Qt5.6 API with C++11. Qt6 itself requires C++17. Python sources remain available unchanged beside this directory.

On Linux, install a C++ compiler, CMake and the Qt development packages for Widgets, PrintSupport and Test. Qt6 also needs Core5Compat for QTextCodec. Debian package names are qtbase5-dev for Qt5, or qt6-base-dev and qt6-5compat-dev for Qt6.

```sh
cmake -S cpp -B build-qt5 -DBUNNYPAD_QT=5 -DCMAKE_BUILD_TYPE=Release
cmake --build build-qt5
ctest --test-dir build-qt5 --output-on-failure
QT_QPA_PLATFORM=offscreen build-qt5/bunnypad --smoke-test

cmake -S cpp -B build-qt6 -DBUNNYPAD_QT=6 -DCMAKE_BUILD_TYPE=Release
cmake --build build-qt6
ctest --test-dir build-qt6 --output-on-failure
QT_QPA_PLATFORM=offscreen build-qt6/bunnypad --smoke-test
```

BUNNYPAD_QT=AUTO prefers Qt6 and otherwise uses Qt5.15. LEGACY allows Qt5.6 or newer and marks the application as Legacy Edition. Running LEGACY against Qt5.15 only checks that configuration, not the real Qt5.6 SDK or XP compatibility. The application deliberately avoids post-5.6 Qt5 APIs, including newer font-metric and text-editor conveniences. The project declares CMake 3.1 as its minimum, but the chosen modern Qt6 SDK may require a newer CMake.

For an XP 32-bit build, use an actual Qt5.6.x MinGW 4.9.2 32-bit SDK and its matching compiler. Set QTDIR to that SDK directory and put the matching MinGW bin directory first on PATH. From the repository root, use an older-compatible CMake invocation.

```bat
mkdir build-legacy
cd build-legacy
cmake -G "MinGW Makefiles" -DBUNNYPAD_QT=LEGACY -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="%QTDIR%" ..\cpp
mingw32-make
bunnypad.exe
```

The Legacy executable requests the Windows 5.1 subsystem when built with MinGW. This is not enough by itself to make a modern compiler or modern Qt runtime XP compatible. Deploy the matching Qt5Core, Qt5Gui, Qt5Widgets and Qt5PrintSupport DLLs, the matching MinGW runtime DLLs, and platforms/qwindows.dll. Use the SDK's deployment tooling or a qt.conf appropriate for your installation. Only ship plugins compiled for the same architecture, Qt edition and compiler ABI. Test the resulting package on real XP before distributing it. Neither an actual Qt5.6 build nor XP execution has been verified here. Windows 2000 with an Extended Kernel is also unverified and is not a supported promise.

The document core depends on QtCore, not QtWidgets. It detects and preserves UTF-8, UTF-8 BOM, UTF-16LE/BE BOM and Latin-1. UTF-16 without a BOM is not guessed. Internally text uses LF. Files containing mixed endings normalize to CRLF if any CRLF exists, otherwise CR if present, otherwise LF. Original mixed bytes are therefore not preserved. Decoded NUL characters and files over 16 MiB are rejected. Invalid BOM-marked data is rejected rather than guessed. Encoding conversion that loses Latin-1 characters is rejected. Save As or the Encoding menu can select UTF-8.

Saving uses QSaveFile with direct-write fallback disabled, which writes a sibling temporary file and atomically replaces the destination. A save failure leaves the previous destination intact under the filesystem's normal atomic-replace guarantees. Saving through a symbolic link is refused; use Save As. This is not a promise against arbitrary storage failure or power loss. Recovery snapshots use an atomic JSON file in the application-data directory. A QLockFile prevents multiple windows from sharing that recovery slot. Recovery is best effort at the selected interval and may contain sensitive plaintext. Recent-file history can be cleared in its menu.

The editor includes a line-number gutter, find/replace bar, optional regular-expression search, case matching, print/PDF export, persistent settings, font/wrap/status/toolbar controls, and recent files. Replacement text is literal, not a regular-expression replacement-template language. Replace All matches the original text before editing, so self-containing replacements and zero-width matches terminate. Tabs are optional and disabled by default. Python and JSON highlighting are built in, and approved plugins can supply additional language rules. There is no background update downloader.

Translation resources use res/values/strings.xml, res/values-de/strings.xml and res/values-es/strings.xml, loaded by QXmlStreamReader at runtime from the packaged resources. Missing or empty individual strings fall back to English. Preferences can override the system language and takes effect after restart. The supplied old German and Spanish TS files contained only unfinished empty translations. Their converted locale resources are consequently empty rather than invented translations. Add translated string elements using the English names and rebuild the resources. Archival legacy keys preserve the old source strings.

Styles remain QSS files. Installation assets and embedded resources are pristine defaults. Missing individual assets are restored into the per-user application-data assets directory, including qss/stylesheet.qss and qss/old-default-stylesheet.qss. The active stylesheet is always the user assets/qss/stylesheet.qss. A missing file is restored even if the rest of the directory exists. Empty, unreadable, oversized or invalid QSS falls back to the installation default and then the embedded emergency default. Existing broken user content is left intact for inspection. Stylesheets must be UTF-8 and at most 256 KiB.

Preferences provide Default, Classic, Light, Dark and System choices. Selecting one copies its QSS into the active user file. System uses the platform appearance rather than tracking an operating-system theme notification service. The customizer edits QSS directly, with color controls for the interface, editor, selection, gutter and accent, an editor font picker and live preview. Save updates only the active user stylesheet. Save as new user theme creates another QSS file in the user directory. Import and Export operate on QSS. Cancel restores the previous appearance. Reset copies the pristine install default back into the user file. The customizer never writes an installation stylesheet. Menubar rules are part of default QSS, and the floating toolbar still changes its FloatingWindow object name and repolishes immediately.

Native plugins use the versioned interface in plugin.h and JSON metadata embedded by Q_PLUGIN_METADATA. The sample in sample/ adds an uppercase transformation. Copy its built shared library manually into the application-data plugins directory, not beside a document. Both the global plugin system and each plugin are disabled until explicitly enabled or approved. Inspect a module in Tools, Plugins, review its manifest, hash and heuristic warnings, approve its SHA-256 pin, and restart after enabling the system. Trusted modules then load automatically. A changed binary loses trust. Revoking trust or disabling the system takes effect after restart because already-running native code cannot be safely unloaded.

The scanner reads PE import names and ELF dynamic-symbol tables without loading the module. It flags common network, process execution, registry, process injection and dynamic-loader names. Malformed or unsupported formats and unscanned delay imports are disclosed. A clean scan does not establish safety. Manifests are self-reported. Obfuscated calls, dependent libraries and same-user file races can evade this check. Native plugins have the full permissions of the application and are not sandboxed. Only the selected module is pinned, not its dependency graph. Plugin files and the plugin directory cannot be symbolic links. Document directories are never searched for BunnyPad modules. Launch with --safe-mode to skip native plugins if one causes trouble.

The sample provides actions(), transform(), opened() and saved() hooks through API 1.0. An optional, separately versioned BunnyPadToolPlugin interface adds non-editing runTool(), helpActions() and showHelp() hooks without changing the API 1.0 ABI. Plugins implementing it receive a read-only document snapshot and a parent widget; the host does not run their transformation or create an undo edit. All declared actions of such a plugin are tool actions. The separate bunnypad_bnucode module is the first official language example, with a bounded interpreter and embedded Help reference. See ../docs/bnucode.md and ../examples/bnucode/. It is built alongside the samples but is neither installed nor trusted automatically. The open/save hooks are notifications after successful operations. Action transformations operate on the current document and become undoable edits. Rebuild plugins separately for each Qt/compiler ABI. Keep Qt's own platform/image plugins and native plugin dependencies under your deployment's control as well.

To reproduce the Linux comparison, build the two native directories above. Optionally configure build-legacy-check with BUNNYPAD_QT=LEGACY to include a clearly labelled compatibility configuration. Install PyQt5, PyQt6, requests, fpdf and distro in an isolated Python environment, then run the harness using that environment's interpreter.

```sh
python3 bench/run.py --runs 3 --python /path/to/venv/bin/python
```

The harness benchmarks the unchanged PyQt5/main.py and PyQt6/main.py as well as native builds. It supplies dialog inputs and hides the Python window before quitting so the exit-confirmation dialog is not timed. It does not replace the editor algorithms. All variants receive the same exact 1 MiB and 15 MiB UTF-8, UTF-16 and CRLF fixtures. Output includes raw and median CSVs, toolkit versions, first-paint startup, open/save/decode/find/replace times, idle RSS and peak RSS. Numbers are Linux offscreen measurements with warm filesystem cache, not XP measurements. Results and limitations are in REPORT.md.

The original branding, reachable nested credits/snails and cake/momentum eggs, randomized About phrases and April 11 / September 15 exit eggs are retained. The credit dialogs include H34TW4V3 for the original encoding and line-ending work, Kat for this rewrite, and a CharaROM link. The source remains under Apache-2.0; Qt and its runtime dependencies retain their own licences.

Ordinary Save and Save As take a plain-text snapshot on the GUI thread and stream encoding, atomic writing and sync on a worker thread. Editing remains available. Menus and the toolbar are disabled during that save, and further saves, opening, creating a document and closing are refused until it completes. Changes typed during the save remain marked unsaved and retain their recovery snapshot. Errors return to the GUI thread. Saving from the unsaved-changes confirmation remains synchronous so closing or opening cannot continue before a successful durable save.

The benchmark's save_ui measurement adds initial snapshot/dispatch time and completion-handler GUI work. The save measurement is elapsed time through durable replacement and the main-thread completion callback, including scheduling. save_peak_rss is process high-water RSS at save completion, whereas peak_rss includes subsequent find/replace and roundtrip verification. Neither RSS measure isolates allocations belonging only to saving. Native durability is not equivalent to Python's direct-write save.

BunnyPadHighlightPlugin/1.0 is a separate optional interface; existing plugin
vtables and IIDs are unchanged. languages() returns copied BunnyPadLanguage
descriptors (stable unique id, display name, extensions without dots, optional
lineComment, ordered rules). First loaded id wins. Each rule provides a regex,
a role (keyword/string/comment/number/function/operator), and optionally an
endPattern plus a positive unique state for multiline spans. Empty endPattern
means a single-block token. Earlier rules win ties, and accepted spans consume
their contents, so put comments and strings before keywords. State zero means
normal text. A multiline delimiter ending a block can propagate across empty
blocks. These are declarative descriptors, not paint-time plugin callbacks.

The status language picker and View action offer plain text or approved plugin
languages. Opening/recovering files and successful Save As select by extension;
manual selection lasts until another path is opened. No plugin is installed or
approved by selecting an extension. bnucode registers .bnu/.bnucode, its exact
uppercase keywords, double-quoted escaped strings, numbers, operators and
whole-line ~ comments through this hook.

Colors come from hidden QWidget palette swatches named syntax_keyword,
syntax_string, syntax_comment, syntax_number, syntax_function, syntax_operator.
QSS can set them with e.g. QWidget#syntax_keyword { color: palette(link); }.
Existing themes fall back to the editor palette (link, link-visited, text and
disabled text), not fixed RGB colors. The host adds bold keywords and italic
comments. Theme previews refresh highlighting without modifying document text.

Limits are 32 languages per plugin and 128 total, 64 rules per language, 512 UTF-16 units per
pattern, 4096 per block, and 1 Mi UTF-16 units per document. Each block has a
2048-operation and 4 ms cooperative budget. PCRE/PCRE2 patterns are prefixed with
host-owned LIMIT_MATCH=1000 and LIMIT_RECURSION=64; plugin start verbs are rejected.
An engine error or exceeded budget pauses further highlighting and adds a
status note. Selecting a language again retries, or choose plain text. Existing
colored blocks can remain when the budget trips, until a rehighlight. This is
bounded best-effort responsiveness, not a hard real-time deadline. Regex
compilation and a single engine operation cannot be interrupted by the timer.
Native modules still have full user privileges; declarative rule limits do
not sandbox plugin code.

Editing conveniences now include Ctrl+D to duplicate the current line,
Alt+Up/Down to move the current line, and Ctrl+/ to toggle line comments over
selected blocks for a language with a known lineComment token. Comment toggles
and line operations are single undo steps; line movement/duplication deliberately
operate on the cursor's line, not arbitrary multi-line selections. The status
bar reports selected UTF-16 code units. Current-line and bounded textual bracket
matching use the editor palette; matching is not aware of strings/comments and
scans at most 10,000 characters. Ctrl+wheel, Ctrl+=/Ctrl++ and Ctrl+- zoom between
6 and 72 points; Ctrl+0 resets to 11 points. The existing font preference persists
zoom. Wrap, geometry and go-to-line were already implemented and remain intact.
Find/replace fields and the editor now have explicit accessible names.

Dropping exactly one local file opens it through the ordinary unsaved-change and
save-in-flight guards. Multiple files, directories and remote URLs are rejected,
rather than silently selecting one or inserting a file URL. Ordinary text drops
still work. Tabs can be enabled in Preferences and remain disabled by default.

File and parent-directory watches catch in-place changes, atomic replacements
and removal/recreation. Application activation also rechecks the content hash.
The reload prompt defaults to keeping editor text and explicitly warns when
reload discards unsaved edits. Declining reload does not bless the new disk
version: a later save requires a separate explicit overwrite confirmation,
defaulting to Cancel, even if no watcher event has been delivered yet. Successful
saves and opens establish a new baseline. Missing/unreadable/oversize files retain
the editor buffer if reload fails. Hashes are bounded by the document size cap.
This is not transactional locking against another process writing during the
read/hash or confirmation/save intervals. Recovery cannot reconstruct a disk
baseline from before a crash. It remains best-effort conflict detection, not a
guarantee against concurrent writes.

Linux Clang is supported alongside GCC. Use separate build directories and the same installed Qt headers, libraries and plugin toolchain within each directory. These commands enable compiler warnings rather than suppressing Clang diagnostics.

```sh
cmake -S cpp -B build-clang-qt5 -DBUNNYPAD_QT=5 -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_BUILD_TYPE=Release '-DCMAKE_CXX_FLAGS=-Wall -Wextra'
cmake --build build-clang-qt5 -j1
ctest --test-dir build-clang-qt5 --output-on-failure

cmake -S cpp -B build-clang-qt6 -DBUNNYPAD_QT=6 -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_BUILD_TYPE=Release '-DCMAKE_CXX_FLAGS=-Wall -Wextra'
cmake --build build-clang-qt6 -j1
ctest --test-dir build-clang-qt6 --output-on-failure

cmake -S cpp -B build-clang-asan-qt6 -DBUNNYPAD_QT=6 -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_BUILD_TYPE=Debug -DBUNNYPAD_SANITIZERS=ON '-DCMAKE_CXX_FLAGS=-Wall -Wextra'
cmake --build build-clang-asan-qt6 -j1
ASAN_OPTIONS=detect_leaks=0 UBSAN_OPTIONS=halt_on_error=1 ctest --test-dir build-clang-asan-qt6 --output-on-failure
```

The offscreen GUI tests exercise system Qt libraries which are not themselves sanitizer-instrumented. Leak detection is disabled for these runs because the offscreen platform and system libraries retain process-lifetime allocations. Address and undefined-behaviour checks remain enabled. Change BUNNYPAD_QT to 5 in a separate Clang sanitizer directory to check Qt5 too. GCC accepts the same warning and sanitizer options with its own build directory. A Clang Linux build says nothing about Windows XP support. An llvm-mingw build would still require a proven XP-compatible compiler runtime, matching Qt5.6 SDK, plugin ABI and actual XP execution; none is established by these commands.

The hostile-input threat model and remaining filesystem/plugin/parser limitations are documented in SECURITY.md. Native plugins are not sandboxed.

Clang libFuzzer targets are opt-in and compile their own instrumented core, without changing the ordinary application targets. Run them from the repository root using writable copies of the seed corpora so generated cases do not modify tracked seeds.

```sh
cmake -S cpp -B build-fuzz -DBUNNYPAD_QT=6 -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_BUILD_TYPE=Debug -DBUNNYPAD_BUILD_FUZZERS=ON
cmake --build build-fuzz --target fuzz_session fuzz_highlighter -j1
mkdir -p fuzz-session-work fuzz-highlighter-work
cp cpp/fuzz/corpus-session/* fuzz-session-work/
cp cpp/fuzz/corpus-highlighter/* fuzz-highlighter-work/
ASAN_OPTIONS=detect_leaks=0 UBSAN_OPTIONS=halt_on_error=1 build-fuzz/fuzz_session -max_total_time=60 -max_len=65536 -timeout=3 -rss_limit_mb=1024 fuzz-session-work
ASAN_OPTIONS=detect_leaks=0 UBSAN_OPTIONS=halt_on_error=1 build-fuzz/fuzz_highlighter -max_total_time=60 -max_len=16384 -timeout=3 -rss_limit_mb=1024 fuzz-highlighter-work
```

These smoke campaigns intentionally cap mutation size below the production recovery limit. Regression tests separately cover the production document/count limits. The highlighter harness drives malformed JSON language/rule descriptors, text, repeated switches and format-range invariants. The session harness checks parser atomicity and successful-result bounds. Neither harness loads plugins, restores files or interprets a crash snapshot as executable instructions.
