// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "builtin_languages.h"
typedef BunnyPadHighlightRule Rule;
static BunnyPadLanguage python(){
 BunnyPadLanguage l;l.id="python";l.name="Python";l.lineComment="#";l.extensions<<"py"<<"pyw";
 // Prefixes: r, u, b, f and the two-letter rb, br, rf, fr combinations in any case.
 const QString prefix="(?:\\b(?:[rR][bBfF]|[bBfF][rR]|[rRuUbBfF]))?";
 // Triple quoted strings continue across lines. The end skips backslash escapes.
 l.rules<<Rule(prefix+"\"\"\"","string","(?<!\\\\)(?:\\\\\\\\)*\"\"\"",1)
  <<Rule(prefix+"'''","string","(?<!\\\\)(?:\\\\\\\\)*'''",2)
  <<Rule(prefix+"\"(?:\\\\.|[^\"\\\\])*\"","string")
  <<Rule(prefix+"'(?:\\\\.|[^'\\\\])*'","string")
  <<Rule("#.*","comment")
  <<Rule("^\\s*@[A-Za-z_][\\w.]*","function")
  <<Rule("(?<=\\bdef )[A-Za-z_]\\w*|(?<=\\bclass )[A-Za-z_]\\w*","function")
  <<Rule("\\b(?:False|None|True|and|as|assert|async|await|break|class|continue|def|del|elif|else|except|finally|for|from|global|if|import|in|is|lambda|nonlocal|not|or|pass|raise|return|try|while|with|yield)\\b","keyword")
  <<Rule("\\b(?:print|len|range|int|str|float|list|dict|set|tuple|bool|open|type|isinstance|enumerate|zip|map|filter|sorted|sum|min|max|abs|any|all|input|super|object|repr|id|hash|iter|next|reversed|bytes)\\b","function")
  <<Rule("\\b(?:0[xX][0-9a-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+|(?:[0-9][0-9_]*(?:\\.[0-9_]*)?|\\.[0-9][0-9_]*)(?:[eE][+-]?[0-9]+)?[jJ]?)\\b","number")
  <<Rule("[-+*/%=<>!&|^~@:]","operator");
 return l;
}
static BunnyPadLanguage json(){
 BunnyPadLanguage l;l.id="json";l.name="JSON";l.extensions<<"json";
 const QString str="\"(?:\\\\.|[^\"\\\\])*\"";
 // A key is a string followed by a colon on the same line. Keys come first so they win ties.
 l.rules<<Rule(str+"(?=\\s*:)","function")
  <<Rule(str,"string")
  <<Rule("-?(?:0|[1-9][0-9]*)(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?","number")
  <<Rule("\\b(?:true|false|null)\\b","keyword")
  <<Rule("[{}\\[\\],:]","operator");
 return l;
}
static BunnyPadLanguage bnucode(){
 BunnyPadLanguage l;l.id="bnucode";l.name="bnucode";l.extensions<<"bnu"<<"bnucode";l.lineComment="~";
 l.rules<<Rule("^\\s*~.*","comment")<<Rule("\"(?:\\\\.|[^\"\\\\])*\"","string")
  <<Rule("\\b(?:BURROW|CARROT|THUMP|POPUP|SNIFF|UNSNIFF|HOP|FROM|TO|LANDED|NIBBLE|BINKY|FLOP)\\b|\\b(?:FOUND|NOPE)\\?","keyword")
  <<Rule("\\b[0-9]+(?:\\.[0-9]+)?\\b","number")<<Rule("[+*/=<>!-]","operator");
 return l;
}
QList<BunnyPadLanguage> builtinLanguages(){return QList<BunnyPadLanguage>()<<python()<<json()<<bnucode();}
