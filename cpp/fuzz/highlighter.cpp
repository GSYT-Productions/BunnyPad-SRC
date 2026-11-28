// SPDX-License-Identifier: Apache-2.0
#include "highlighter.h"
#include <QApplication>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QTextBlock>
#include <QTextLayout>
#include <cstdint>
#include <cstdlib>
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data,size_t size){
 if(size>65536)return 0;
 static int argc=1;static char name[]="bunnypad-fuzz";static char *argv[]={name,0};
 static QApplication *application=[](){qputenv("QT_QPA_PLATFORM","offscreen");return new QApplication(argc,argv);}();
 Q_UNUSED(application);
 QJsonObject object=QJsonDocument::fromJson(QByteArray(reinterpret_cast<const char*>(data),int(size))).object();
 QWidget widget;QTextDocument document;RuleHighlighter highlighter(&document,&widget);
 BunnyPadLanguage language;
 for(const QJsonValue &value:object["rules"].toArray()){
  QJsonObject r=value.toObject();BunnyPadHighlightRule rule(r["start"].toString(),r["role"].toString(),r["end"].toString(),r["state"].toInt());
  language.rules<<rule;
  if(language.rules.size()>65)break;
 }
 document.setPlainText(object["text"].toString());
 highlighter.setLanguage(language);highlighter.rehighlight();
 for(QTextBlock block=document.begin();block.isValid();block=block.next()){
  foreach(QTextLayout::FormatRange range,block.layout()->formats())
   if(range.start<0||range.length<0||range.start+range.length>block.text().size())std::abort();
 }
 // Repeated switches exercise stale state and limiter reset.
 language.rules.clear();highlighter.setLanguage(language);highlighter.rehighlight();
 return 0;
}
