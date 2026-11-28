// SPDX-License-Identifier: Apache-2.0
#include "highlighter.h"
#include <QTextDocument>
#include <QTextCharFormat>
#include <QSet>
#include <QStyle>
RuleHighlighter::RuleHighlighter(QTextDocument *d,QWidget *e)
 :QSyntaxHighlighter(d),editor(e),stopped(false){
 const QStringList roles=QStringList()<<"keyword"<<"string"<<"comment"<<"number"<<"function"<<"operator";
 foreach(QString role,roles){QWidget *w=new QWidget(e);w->setObjectName("syntax_"+role);w->hide();swatches[role]=w;}
 refreshColors();
}
void RuleHighlighter::refreshColors(){
 foreach(QString role,swatches.keys()){
  QPalette p=editor->palette();
  QColor c=role=="comment"?p.color(QPalette::Disabled,QPalette::Text):
   role=="keyword"||role=="function"?p.color(QPalette::Link):
   role=="number"?p.color(QPalette::LinkVisited):p.color(QPalette::Text);
  p.setColor(QPalette::WindowText,c);QWidget *w=swatches[role];w->setPalette(p);
  w->style()->unpolish(w);w->style()->polish(w);w->ensurePolished();
 }
 rehighlight();
}
QTextCharFormat RuleHighlighter::formatFor(const QString &role)const{
 QTextCharFormat f;f.setForeground(swatches.value(role)->palette().color(QPalette::WindowText));
 if(role=="keyword")f.setFontWeight(QFont::Bold);
 if(role=="comment")f.setFontItalic(true);
 return f;
}
bool RuleHighlighter::setLanguage(const BunnyPadLanguage &language){
 rules.clear();stopped=false;
 if(language.rules.size()>64){rehighlight();return false;}
 QSet<int> states;
 foreach(const BunnyPadHighlightRule &source,language.rules){
  if(!swatches.contains(source.role)||source.pattern.isEmpty()||source.pattern.size()>512||source.endPattern.size()>512||
     source.state<0||(!source.endPattern.isEmpty()&&(source.state==0||states.contains(source.state)))){
   rules.clear();rehighlight();return false;
  }
  // PCRE/PCRE2 engine limits apply inside each match, not only between calls.
  // Disallow start verbs/options which could replace these host-owned limits.
  if(source.pattern.contains("(*")||source.endPattern.contains("(*")){
   rules.clear();rehighlight();return false;
  }
  Rule r;r.role=source.role;r.state=source.state;
  const QString prefix="(*LIMIT_MATCH=1000)(*LIMIT_RECURSION=64)";
  r.start=QRegularExpression(prefix+source.pattern);
  if(!source.endPattern.isEmpty())r.end=QRegularExpression(prefix+source.endPattern);
  if(!r.start.isValid()||(!source.endPattern.isEmpty()&&!r.end.isValid())){
   rules.clear();rehighlight();return false;
  }
  if(!source.endPattern.isEmpty())states.insert(source.state);
  rules.append(r);
 }
 rehighlight();return true;
}
void RuleHighlighter::stop(){if(!stopped){stopped=true;emit limited();}}
void RuleHighlighter::highlightBlock(const QString &text){
 setCurrentBlockState(0);
 if(rules.isEmpty())return;
 if(stopped||document()->characterCount()>1024*1024||text.size()>4096){stop();return;}
 QElapsedTimer clock;clock.start();int operations=0;
 // A span claims its text, so strings/comments can precede keywords.
 int offset=0;int continuation=previousBlockState();
 while(offset<text.size()){
  if(++operations>2048||clock.elapsed()>4){stop();return;}
  int best=text.size();int length=0;const Rule *chosen=0;
  foreach(const Rule &r,rules){
   if(++operations>2048||clock.elapsed()>4){stop();return;}
   if(continuation>0&&r.state==continuation&&!r.end.pattern().isEmpty()){
    chosen=&r;best=offset;length=0;break;
   }
   QRegularExpressionMatch m=r.start.match(text,offset);
   if(!m.isValid()){stop();return;}
   if(m.hasMatch()&&m.capturedStart()<best){chosen=&r;best=int(m.capturedStart());length=int(m.capturedLength());}
  }
  if(!chosen)break;
  int end=best+qMax(1,length);
  if(!chosen->end.pattern().isEmpty()){
   QRegularExpressionMatch m=chosen->end.match(text,continuation==chosen->state?offset:best+length);
   if(!m.isValid()){stop();return;}
   if(m.hasMatch())end=int(m.capturedEnd());
   else {end=text.size();setCurrentBlockState(chosen->state);}
  }
  // Exotic lookarounds and zero-width matches must never produce a backwards
  // or out-of-block format range, regardless of regex-engine behaviour.
  if(best<offset||best>text.size()||end<best||end>text.size()){stop();return;}
  setFormat(best,end-best,formatFor(chosen->role));offset=qMax(best+1,end);continuation=0;
 }
 // Empty blocks inside spans retain the continuation state.
 if(text.isEmpty()&&previousBlockState()>0)setCurrentBlockState(previousBlockState());
}
