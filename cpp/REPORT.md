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


The following performance, hardening and build-file follow-up was completed on November 28, 2026, after the original report above. The earlier tables are preserved as historical results, not silently replaced. All work remained local on cpp-rewrite.

Valgrind Massif identified large avoidable conversion allocations, including a full QString copy during CRLF substitution and an oversized whole-file UTF-8 byte buffer. Before/after profiles and ms_print output are retained in bench/optimization/profiles. For the same 15 MiB CRLF GUI scenario, maximum sampled heap including allocator overhead fell from 290,903,704 to 260,431,808 bytes. That measures instrumented heap, not native RSS or native timing.

Saves now encode bounded 32,768-character chunks directly into the atomic temporary file, converting line endings while assembling each chunk. Codec state persists across chunks, surrogate pairs are not split, and BOM/encoding-error behavior is tested. The standalone encode API uses the same encoder. BOM decoding uses an offset rather than copying the input buffer, and newline normalization compacts the decoded QString in place. We did not replace the editor model, remove its toPlainText snapshot, or eliminate all whole-file open/verification buffers.

Atomicity and durability were not traded for speed. Direct-write fallback remains disabled. Writes explicitly flush Qt buffers, sync the file descriptor with fsync or _commit before QSaveFile commit, and sync the containing directory after rename on POSIX. A directory-sync failure after rename reports that the replacement happened but durability could not be confirmed. Filesystems/devices can still fail or misreport persistence; power-cut behavior was not tested. Python still performs its original direct write, so its save numbers are not an equivalent atomic-durable workload.

The fresh-process comparison below uses three runs per variant and file, identical fixtures and correctness assertions, warm filesystem cache, and the same original Python applications. Each process executes the full decode/open/save/find/replace scenario for exactly one file. Peak RSS is the process lifetime high-water mark for that scenario, not save-only allocation. Raw rows, medians and metadata are retained in bench/optimization/before and bench/optimization/final. The intermediate after directory records the streaming optimization before the later hardening changes. Toolkit differences from the original report still apply. Shared-host scheduling creates substantial timing variability; these small samples are observations, not guaranteed speedups.

| Edition and 15 MiB input | Before save ms | Final save ms | Before peak MiB | Final peak MiB |
|---|---|---|---|---|
| C++ Qt6, utf8 | 177.05 | 106.84 | 297.70 | 267.87 |
| C++ Qt6, utf16 | 125.74 | 82.64 | 194.35 | 179.43 |
| C++ Qt6, crlf | 263.75 | 164.85 | 281.55 | 266.53 |
| C++ Qt5.15, utf8 | 173.87 | 120.42 | 288.78 | 258.31 |
| C++ Qt5.15, utf16 | 126.55 | 80.59 | 160.71 | 159.79 |
| C++ Qt5.15, crlf | 242.54 | 180.83 | 272.78 | 257.15 |
| Legacy configuration on Qt5.15, utf8 | 234.62 | 106.92 | 288.88 | 258.40 |
| Legacy configuration on Qt5.15, utf16 | 111.41 | 68.24 | 160.54 | 159.70 |
| Legacy configuration on Qt5.15, crlf | 268.46 | 153.92 | 272.83 | 257.27 |

| Fresh 15 MiB input | Final C++ Qt6 save ms | Final Python Qt6 save ms | Final C++ peak MiB | Final Python peak MiB |
|---|---|---|---|---|
| utf8 | 106.84 | 126.63 | 267.87 | 224.73 |
| utf16 | 82.64 | 68.59 | 179.43 | 168.48 |
| crlf | 164.85 | 128.81 | 266.53 | 233.22 |

The fresh-run results improve native save time and memory compared with its own baseline, but do not show a universal win over Python. Native peak RSS remains higher, and UTF-16/CRLF saves remain slower than Python in the final Qt6 sample. The original all-six-files-per-process harness was also rerun with three processes per edition. Those unmodified cumulative semantics are recorded separately in bench/optimization/final-cumulative. Final Qt6 cumulative 15 MiB saves were 104.90 ms UTF-8, 75.22 ms UTF-16 and 144.02 ms CRLF, versus Python 87.43, 60.66 and 86.83 ms. Final maximum cumulative peak was 290.73 MiB native and 234.25 MiB Python. Do not compare cumulative maxima directly to the fresh-file peaks above.

The subsequent hardening pass applies compiler-probed stack protection, optimized Linux _FORTIFY_SOURCE=2, debug libstdc++ assertions, Linux PIE/RELRO/immediate binding/non-executable stack, and supported Windows image mitigations. ELF output was inspected for PIE, GNU_RELRO, BIND_NOW and non-executable stack. MinGW linker options are probed rather than presumed present. High-entropy ASLR is requested only for 64-bit non-Legacy MinGW targets; 32-bit Legacy retains subsystem 5.1. MSVC uses its corresponding stack/image flags. The available i686 MinGW compiler was version 13, not 4.9. GCC 4.9 documents strong stack protection, but neither actual MinGW 4.9 builds nor MSVC builds were performed.

Windows runtime DLL policy resolves newer APIs dynamically. Where SetDefaultDllDirectories works, searches are restricted to the application directory and System32. Otherwise SetDllDirectoryW with an empty path removes the current working directory when available. The fallback is available from XP SP1 and still leaves PATH searching; XP RTM or an unmodified Windows 2000 installation may have neither function. This runs after process startup and cannot protect the executable's initial imports. Qt plugin-path environment overrides are removed before QApplication and Qt plugin search is restricted as before. These are reductions in DLL planting exposure, not a sandbox or a claim that every legacy loader/dependency is safe.

Approved native plugins must resolve to an absolute canonical direct child of the dedicated plugin directory. Symlinks and ancestor redirects are rejected, binary size is limited before hashing/metadata inspection, manifests are bounded and their name/IID/API validated, and the path is rechecked before load. Existing hash approval and warnings remain. Shared-library dependencies are not pinned, native code retains the user's privileges, heuristic import scanning can miss malicious behavior, and same-user replacement races are not fully eliminated.

Translation XML is limited to 1 MiB, 4,096 strings, bounded keys/values and shallow resources/string nesting. DTD and entity-reference tokens are rejected. QSS retains its pre-read byte bound and structural validation. Recovery files are owner-read/write-only on POSIX; Windows uses an explicit protected owner-only DACL, exclusive sibling-temporary creation, FlushFileBuffers and write-through replacement. The standalone Windows helper and dynamic DLL policy were cross-compiled with XP API definitions, and PE subsystem/imports were inspected. No full Windows Qt executable or XP runtime was available, so Windows behavior and actual Qt5.6 compatibility remain unverified.

Regression tests cover every supported encoding with every line ending, emoji/surrogate chunk boundaries, mixed CRLF input, BOM-only files, late unrepresentable characters, NUL/oversize failures and preservation of the existing destination after a failed streamed save. Parser/plugin tests cover malicious XML, structural/size bounds, redirected plugin directories and pin changes. A deterministic 512-case fuzz-style loop exercises decoders, XML and binary import inspection. Recovery testing also caught and fixed rejection of unsaved emoji when the chosen document encoding was Latin-1; recovery now preserves that text independently of whether the selected final-save encoding can represent it.

The final Qt6, Qt5.15 and Legacy-configuration builds each passed both core and UI CTest targets. Final Debug Qt5 and Qt6 ASan/UBSan builds passed both targets with no sanitizer reports. Leak detection was disabled because the system Qt/platform stack is not instrumented; this is not a leak-free claim. The Legacy run still uses installed Qt5.15, not Qt5.6. Qt6 requires C++17; the Qt5 and Legacy code paths retain C++11.

Build-file cleanup keeps CMake minimum 3.1 and moves variant selection into cpp/cmake/Variants.cmake and hardening into cpp/cmake/Hardening.cmake. The main CMakeLists.txt now has short section comments and sorted one-source-per-line lists. The three native configurations were rebuilt after this refactor. Modern installed CMake was used, so execution with CMake 3.1 itself is not independently tested.

The follow-up implementation commits are 94b033f for streaming performance and harness changes, 654da28 for toolchain hardening, bf4b736 for parser/plugin/DLL and durability protections, 87a5775 for build readability, d07a932 for Windows private recovery files, and 6de6198 for encoding-independent recovery. Each is a separate local commit by Kat <kat@chararom.xyz>. A final report/results commit follows them.

Checked platform references include https://learn.microsoft.com/en-us/windows/win32/api/libloaderapi/nf-libloaderapi-setdefaultdlldirectories and https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-setdlldirectoryw for DLL policy, https://man7.org/linux/man-pages/man1/ld.1.html for PE linker mitigation support, and https://gcc.gnu.org/onlinedocs/gcc-4.9.0/gcc/Optimize-Options.html for GCC 4.9 stack protection. XP compatibility is an intended target, not a verified result of this pass.


A further background-save pass was completed on November 28, 2026. The requested total-durable-time goal was not met. The normal Save and Save As actions now return control to the event loop after taking a plain-text snapshot and starting a worker. C++ GUI blocking is below the original Python 82/46/68 ms targets in the Qt6 sample, but total durable saves remain slower than those Python direct-write targets. Moving work off the GUI thread is a responsiveness improvement, not proof of faster disk persistence.

The worker receives only an immutable Document snapshot and never touches widgets or QTextDocument. A single in-flight guard rejects another save, open, new document or close. Menus and the toolbar are disabled until the completion handler finishes. Editing can continue, with an edit-generation counter ensuring newer text is not marked saved and its recovery file is not removed. Errors are displayed on the GUI thread. Save from the unsaved-changes confirmation deliberately remains synchronous so a successful return still means it is safe to close or replace the document. Destruction waits for any worker. Qt Core QThread is the only threading dependency and Qt5 paths remain C++11.

LF encoding now reads directly from the snapshot without making a QString substring copy for every chunk. Other line endings use one linear expansion pass rather than repeated QString replacement. Conversion scratch space remains bounded, now at 262,144 source characters per chunk, reducing small write/allocation overhead. Codec state, surrogate-boundary handling, byte limits, error reporting, permissions and atomic temporary-file replacement remain in place. Explicit file sync and parent-directory sync were not removed, nor replaced with weaker non-durable writes.

The following table compares the prior report's final fresh-file benchmark to three new fresh-process runs per scenario. Before UI time equals synchronous end-to-end save time. After UI time adds snapshot/dispatch and completion-callback GUI execution, not the worker's elapsed time. After durable time includes the worker, sync/rename, event-loop scheduling and completion callback. It excludes any native Save As dialog. Peak RSS is lifetime process high-water across the full scenario, including verification and replacement, using the same semantics before and after. Shared-host variance remains substantial, and before/after samples were not interleaved.

| Edition and 15 MiB input | Before UI ms | After UI ms | Before durable ms | After durable ms | Before peak MiB | After peak MiB |
|---|---|---|---|---|---|---|
| Qt6, utf8 | 106.84 | 32.74 | 106.84 | 95.09 | 267.87 | 268.13 |
| Qt6, utf16 | 82.64 | 20.81 | 82.64 | 83.11 | 179.43 | 180.08 |
| Qt6, crlf | 164.85 | 39.40 | 164.85 | 132.67 | 266.53 | 267.57 |
| Qt5.15, utf8 | 120.42 | 26.89 | 120.42 | 90.75 | 258.31 | 258.66 |
| Qt5.15, utf16 | 80.59 | 8.79 | 80.59 | 54.94 | 159.79 | 160.02 |
| Qt5.15, crlf | 180.83 | 37.84 | 180.83 | 124.94 | 257.15 | 258.23 |
| Legacy configuration on Qt5.15, utf8 | 106.92 | 52.58 | 106.92 | 117.46 | 258.40 | 258.69 |
| Legacy configuration on Qt5.15, utf16 | 68.24 | 7.56 | 68.24 | 69.06 | 159.70 | 160.17 |
| Legacy configuration on Qt5.15, crlf | 153.92 | 28.25 | 153.92 | 119.34 | 257.27 | 258.21 |

The unchanged Python Qt6 application in the new runs took 82.94 ms utf8, 52.88 ms utf16, 97.91 ms crlf. Those are still direct-write rather than atomic-durable saves. Native peak RSS remains higher than Python and has not been eliminated by background saving. The extra save_peak_rss rows record the lifetime peak immediately after saving but before benchmark verification/find/replace. Raw results, medians, stderr and toolkit metadata are retained in bench/optimization/async-final-v2. Earlier profiling and rejected conversion trials are retained outside the repository on the build host in ~/bunnypad-save-trials rather than presented as final results.

Qt6, Qt5.15 and the Legacy configuration each passed core and GUI tests. Qt5 and Qt6 ASan/UBSan builds also passed both targets with leak detection disabled for the uninstrumented system Qt stack. Roundtrip tests span all supported encodings and line endings, an emoji crossing the new 262,144-character boundary, and failures after prior chunks were written while preserving the old file. New GUI tests exercise asynchronous roundtrip, edits during saving, recovery preservation, blocked overlapping saves/open/close, and worker errors. POSIX destination permission preservation is explicitly checked. No Windows Qt SDK or actual Qt5.6 runtime was available, so Windows/XP compatibility and Windows durability remain unverified rather than implied by Linux tests.
