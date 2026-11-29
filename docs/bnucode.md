# bnucode

A tiny bunny language for BunnyPad. Carrots go in, questionable programs come out.

## Build and install

Configure BunnyPad normally, then build the bunnypad_bnucode target. Its module is
written under the build directory's plugins folder. It is a separate native plugin,
never built into the editor. Match the editor's Qt version, compiler and architecture.
Qt6, Qt5.15 and the Qt5.6 Legacy configuration share the same sources.

Copy only the resulting module into the application-data plugins directory shown
in Tools > Plugins. Enable the plugin system, inspect and approve the module's
SHA-256 pin, then restart. Updating the binary requires fresh approval. Do not copy
it into Qt's platform plugin directory. Official examples do not bypass trust checks.

Open a .bnu file or type a program. Choose Tools > Plugin actions > bnucode:
Run bnucode. Output opens in a read-only dialog. Help > bnucode docs opens this
reference. Running never replaces the document, moves its cursor or marks it dirty.
Older API 1.0 hosts do not have the optional tools interface, so upgrade the host
alongside this plugin. The fallback transformation leaves text unchanged.

## A small burrow

    BURROW "lumenovania"
    CARROT song = "LUMENOVANIA"
    THUMP song + " :: chara's theme"
    HOP reset FROM 1 TO 3
      THUMP "*knife swarm*"
    LANDED
    BINKY
    FLOP

Expected output is the title line, three knife swarms, and a bunny hop.

## Grammar

Statements occupy one line. Keywords are uppercase and case-sensitive. Indentation
is decorative. Blank lines and lines beginning with ~ are ignored. There are no
inline comments. BURROW followed by a quoted name is the first non-comment line.

CARROT name = expression assigns a value. Identifiers begin with a letter or
underscore and continue with letters, digits or underscores. THUMP expression
prints one line. NIBBLE name asks for a line of text; cancelling stops execution.
Input is always a string, not automatically a number.

POPUP title text shows a modal message box with an OK button. Title and text are two expressions side by side, for example POPUP "Hi " + name "Welcome". Text is shown as plain text, the title is cut at 80 characters and the body at 1000. At most 3 popups run per program, a fourth stops it with an error. Popup time waiting for you is excluded from the time budget. Outside the GUI, popups print as [popup] title: text.

Strings use double quotes and support backslash escapes for a quote, a backslash,
newline (\n) and tab (\t). Numbers are finite decimal floating point values.
Scientific notation is not part of the syntax. Unary + and -, parentheses, *,
 /, + and - follow ordinary arithmetic precedence. Division by zero is an error.
+ concatenates if either operand is a string. Other arithmetic needs numbers.
Comparisons == != < <= > >= return 1 or 0. Text compares case-sensitively; mixed
text/number comparisons are errors. Chained comparisons evaluate left to right.
A nonzero number or nonempty string is true. An empty string or zero is false.

    SNIFF carrots >= 3
    FOUND?
      THUMP "enough for soup"
    NOPE?
      THUMP "go forage"
    UNSNIFF

FOUND? is required. NOPE? is optional. Either marker can carry a single statement
on the same line instead of a block. Further lines before the next marker are
also in that branch. Nested SNIFF and HOP blocks are supported.

    HOP i FROM 3 TO 1
      THUMP i
    LANDED

Loops include both endpoints, descend automatically when necessary, and evaluate
both bounds once. Bounds must be integers between minus one billion and one billion.
The loop variable remains set after the loop. BINKY prints a small bunny hop.
FLOP stops the entire program, even inside a block. End of source also ends a
program. Statements after FLOP are not evaluated. Blocks are not functions;
there are no calls, recursion, imports, eval, file, network or process operations.

## Limits and safety

The interpreter parses data, not C++, and never executes program text as native code.
It has a 256 Ki-character source limit, 64 Ki-character individual string limit,
256 variables, 32 levels of block/expression nesting, 256 Ki-character output cap,
50,000 execution/parser steps, and 250 milliseconds of computation per run.
Limits count UTF-16 code units. Source, variables and output have bounded memory
use; these are application-level caps, not an OS memory sandbox. Expression and
block recursion are both capped. A long loop, deeply nested expression or runaway
output stops with an error. Error messages include a source line number.

Execution is synchronous and can briefly pause the editor, but stops at the time
or step budget. A single bounded operation can exceed the precise time budget;
this is not a hard real-time guarantee. Input dialogs intentionally wait for the
human and exclude that time from the computation budget. At most 32 prompts are
allowed per GUI run, and each accepts at most 64 Ki characters.

The interpreter restrictions do not sandbox the native plugin itself. Like all
BunnyPad native modules it has the application's permissions, and heuristic import
scanning is not proof of safety. Only install modules you trust.

API 1.0 has no syntax-highlighter hook. This example does not alter the editor's
highlighting or associate file extensions globally. .bnu files open as plain text.
User-facing labels live in the plugin's res/values/strings.xml, embedded alongside
this reference. The initial example supplies English only.
