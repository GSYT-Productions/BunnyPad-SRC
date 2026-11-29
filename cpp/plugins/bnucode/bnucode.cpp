// SPDX-License-Identifier: Apache-2.0
#include "../../plugin.h"
#include "interpreter.h"
#include <QtWidgets>
#include <QXmlStreamReader>
namespace {
QString label(const QString &key) {
 QFile f(":/bnucode/res/values/strings.xml");
 QMap<QString,QString> strings;
 if(f.open(QIODevice::ReadOnly)){QXmlStreamReader xml(&f);while(!xml.atEnd()){xml.readNext();if(xml.isStartElement()&&xml.name()==QLatin1String("string")){QString name=xml.attributes().value("name").toString();strings[name]=xml.readElementText();}}}
 return strings.value(key,key);
}
void showText(QWidget *parent,const QString &title,const QString &text){
 QDialog dialog(parent);dialog.setWindowTitle(title);dialog.resize(680,480);
 QVBoxLayout layout(&dialog);QPlainTextEdit output;output.setReadOnly(true);
 output.setFont(QFontDatabase::systemFont(QFontDatabase::FixedFont));output.setPlainText(text);layout.addWidget(&output);
 QDialogButtonBox buttons(QDialogButtonBox::Close);layout.addWidget(&buttons);
 QObject::connect(&buttons,&QDialogButtonBox::rejected,&dialog,&QDialog::reject);dialog.exec();
}
}
class Bnucode:public QObject,public BunnyPadPlugin,public BunnyPadToolPlugin,public BunnyPadHighlightPlugin {
 Q_OBJECT
 Q_PLUGIN_METADATA(IID BunnyPadPlugin_iid FILE "bnucode.json")
 Q_INTERFACES(BunnyPadPlugin BunnyPadToolPlugin BunnyPadHighlightPlugin)
 bool running=false;
public:
 QList<BunnyPadLanguage> languages()const{
  BunnyPadLanguage l;l.id="bnucode";l.name="bnucode";l.extensions<<"bnu"<<"bnucode";l.lineComment="~";
  l.rules<<BunnyPadHighlightRule("^\\s*~.*","comment")
   <<BunnyPadHighlightRule("\"(?:\\\\.|[^\"\\\\])*\"","string")
   <<BunnyPadHighlightRule("\\b(?:BURROW|CARROT|THUMP|POPUP|SNIFF|UNSNIFF|HOP|FROM|TO|LANDED|NIBBLE|BINKY|FLOP)\\b|\\b(?:FOUND|NOPE)\\?","keyword")
   <<BunnyPadHighlightRule("\\b[0-9]+(?:\\.[0-9]+)?\\b","number")
   <<BunnyPadHighlightRule("[+*/=<>!-]","operator");
  return QList<BunnyPadLanguage>()<<l;
 }
 int apiVersion()const{return 1;}
 QStringList actions()const{return QStringList()<<label("run");}
 QString transform(int,const QString &text){return text;}
 void opened(const QString &){}
 void saved(const QString &){}
 QStringList helpActions()const{return QStringList()<<label("docs");}
 void showHelp(int,QWidget *parent){
  QFile docs(":/bnucode/docs/bnucode.md");
  if(docs.open(QIODevice::ReadOnly))showText(parent,label("docs"),QString::fromUtf8(docs.readAll()));
 }
 void runTool(int,const QString &text,QWidget *parent){
  if(running)return;
  QScopedValueRollback<bool> guard(running,true);
  // All computation is bounded to 250 ms, with lower step and allocation caps.
  // Input is deliberately modal and its human wait is excluded from that budget.
  int prompts=0;
  bnu::Result result=bnu::run(text,[parent,&prompts](const QString &name,QString &value){
   if(++prompts>32)return false;
   QInputDialog dialog(parent);dialog.setWindowTitle(label("input"));
   dialog.setLabelText(label("input_for").arg(name));dialog.setInputMode(QInputDialog::TextInput);
   // Avoid accepting an unbounded paste before the interpreter can validate it.
   QLineEdit *line=dialog.findChild<QLineEdit*>();if(line)line->setMaxLength(65536);
   if(dialog.exec()!=QDialog::Accepted)return false;
   value=dialog.textValue();return true;
  },bnu::Limits(),[parent](const QString &title,const QString &text){
   // Plain text only, modal, one OK button. The interpreter caps this at 3 per run.
   QMessageBox box(QMessageBox::NoIcon,title,text,QMessageBox::Ok,parent);
   box.setTextFormat(Qt::PlainText);box.exec();
  });
  QString output=result.output;
  if(!result.error.isEmpty())output+="\n"+label("error").arg(result.error);
  showText(parent,label("output"),output);
 }
};
#include "bnucode.moc"
