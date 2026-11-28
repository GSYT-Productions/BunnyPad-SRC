// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "window.h"
#include <QDesktopServices>
#include <QTextBlock>
#include <QRegularExpression>
#include <functional>
static QString edition(){
#if defined(BUNNYPAD_LEGACY_EDITION) || QT_VERSION < QT_VERSION_CHECK(5, 7, 0)
 return "Legacy Edition";
#elif QT_VERSION < QT_VERSION_CHECK(6, 0, 0)
 return "Qt 5 Edition";
#else
 return "Qt 6 Edition";
#endif
}
QString Window::trKey(const QString &k)const{return strings.get(k);}
QAction *Window::action(QMenu *m,const QString &k,const QKeySequence &s,const std::function<void()> &fn,const QString &icon){
 QAction *a=m->addAction(trKey(k));a->setShortcut(s);
 if(!icon.isEmpty())a->setIcon(QIcon(":/icons/"+icon+".png"));
 connect(a,&QAction::triggered,this,[fn](bool){fn();});return a;
}
Window::Window():edit(new Editor(this)),sessionLock(0),systemPalette(qApp->palette()),recoveryWarned(false){
 QString error;QString locale=prefs.value("locale","system").toString();if(locale=="system")locale=QLocale::system().name();
 if(!strings.load(":/res",locale,&error))qWarning("%s",qPrintable(error));
 setWindowIcon(QIcon(":/branding/bunnypad.png"));resize(900,650);
 QWidget *center=new QWidget;QVBoxLayout *v=new QVBoxLayout(center);v->setContentsMargins(0,0,0,0);v->setSpacing(0);
 findBar=new QWidget;QHBoxLayout *f=new QHBoxLayout(findBar);
 query=new QLineEdit;replacement=new QLineEdit;query->setPlaceholderText(trKey("find"));replacement->setPlaceholderText(trKey("replace"));
 regex=new QCheckBox(trKey("regex"));caseSensitive=new QCheckBox(trKey("case_sensitive"));findState=new QLabel;
 f->addWidget(query);f->addWidget(replacement);f->addWidget(regex);f->addWidget(caseSensitive);
 auto button=[&](const QString &k,const std::function<void()> &fn){QPushButton *b=new QPushButton(trKey(k));f->addWidget(b);connect(b,&QPushButton::clicked,this,[fn](){fn();});};
 button("previous",[this](){find(true);});button("next",[this](){find();});button("replace",[this](){replaceOne();});button("replace_all",[this](){replaceAll();});button("close",[this](){findBar->hide();edit->setFocus();});
 f->addWidget(findState);findBar->hide();v->addWidget(findBar);v->addWidget(edit);setCentralWidget(center);
 connect(query,&QLineEdit::returnPressed,this,[this](){find();});
 connect(edit,&QPlainTextEdit::cursorPositionChanged,this,&Window::updateStatus);
 connect(edit->document(),&QTextDocument::modificationChanged,this,[this](bool){updateStatus();});
 connect(edit,&QPlainTextEdit::textChanged,this,[this](){doc.text=edit->toPlainText();});
 QFont font;font.fromString(prefs.value("font",QFont("Monospace",11).toString()).toString());edit->setFont(font);
 edit->setLineWrapMode(prefs.value("wrap",true).toBool()?QPlainTextEdit::WidgetWidth:QPlainTextEdit::NoWrap);
 menus();applyTheme();restoreGeometry(prefs.value("geometry").toByteArray());
 tools->setVisible(prefs.value("toolbar",true).toBool());statusBar()->setVisible(prefs.value("statusbar",true).toBool());
 QString dir=QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);QDir().mkpath(dir);
 recoveryPath=dir+"/recovery.json";sessionLock=new QLockFile(dir+"/session.lock");
 if(!sessionLock->tryLock(0)){recoveryPath.clear();QMessageBox::warning(this,"BunnyPad",trKey("recovery_locked"));}
 else recover();
 connect(&recoveryTimer,&QTimer::timeout,this,&Window::snapshot);
 recoveryTimer.start(qBound(5,prefs.value("recovery_seconds",15).toInt(),300)*1000);
 updateStatus();loadPlugins();
}
Window::~Window(){delete sessionLock;}
void Window::menus(){
 tools=addToolBar(trKey("toolbar"));tools->setObjectName("mainToolbar");tools->setIconSize(QSize(20,20));
 QMenu *file=menuBar()->addMenu(trKey("file"));
 tools->addAction(action(file,"new",QKeySequence::New,[this](){newDocument();},"new"));
 tools->addAction(action(file,"open",QKeySequence::Open,[this](){QString p=QFileDialog::getOpenFileName(this,trKey("open"),prefs.value("directory").toString());if(!p.isEmpty())open(p);},"open"));
 tools->addAction(action(file,"save",QKeySequence::Save,[this](){save();},"save"));
 action(file,"save_as",QKeySequence::SaveAs,[this](){save(true);},"saveas");
 recentMenu=file->addMenu(trKey("recent"));recent();
 file->addSeparator();action(file,"pdf",QKeySequence(),[this](){printDocument(true);},"pdf");
 tools->addAction(action(file,"print",QKeySequence::Print,[this](){printDocument(false);},"printer"));
 file->addSeparator();action(file,"exit",QKeySequence::Quit,[this](){close();},"exit");
 QMenu *e=menuBar()->addMenu(trKey("edit"));
 action(e,"undo",QKeySequence::Undo,[this](){edit->undo();},"undo");action(e,"redo",QKeySequence::Redo,[this](){edit->redo();},"redo");e->addSeparator();
 action(e,"cut",QKeySequence::Cut,[this](){edit->cut();},"cut");action(e,"copy",QKeySequence::Copy,[this](){edit->copy();},"copy");action(e,"paste",QKeySequence::Paste,[this](){edit->paste();},"paste");
 action(e,"delete",QKeySequence::Delete,[this](){edit->textCursor().deleteChar();},"delete");
 action(e,"select_all",QKeySequence::SelectAll,[this](){edit->selectAll();});e->addSeparator();
 action(e,"date_time",QKeySequence("F5"),[this](){edit->insertPlainText(QLocale().toString(QDateTime::currentDateTime(),QLocale::ShortFormat));},"datetime");
 action(e,"find",QKeySequence::Find,[this](){showFind();},"find");action(e,"replace",QKeySequence("Ctrl+H"),[this](){showFind();replacement->setFocus();},"replace");
 action(e,"go_to",QKeySequence("Ctrl+G"),[this](){bool ok;int n=QInputDialog::getInt(this,trKey("go_to"),trKey("line"),1,1,edit->blockCount(),1,&ok);if(ok){edit->setTextCursor(QTextCursor(edit->document()->findBlockByNumber(n-1)));edit->centerCursor();}});
 QMenu *format=menuBar()->addMenu(trKey("format"));QAction *wrap=action(format,"wrap",QKeySequence(),[this](){bool w=edit->lineWrapMode()==QPlainTextEdit::NoWrap;edit->setLineWrapMode(w?QPlainTextEdit::WidgetWidth:QPlainTextEdit::NoWrap);prefs.setValue("wrap",w);});wrap->setCheckable(true);wrap->setChecked(prefs.value("wrap",true).toBool());
 action(format,"font",QKeySequence(),[this](){bool ok;QFont f=QFontDialog::getFont(&ok,edit->font(),this);if(ok){edit->setFont(f);prefs.setValue("font",f.toString());}},"font");
 QMenu *enc=format->addMenu(trKey("encoding"));
 foreach(QString name,QStringList()<<"utf-8"<<"utf-8-bom"<<"utf-16-le"<<"utf-16-be"<<"latin-1"){QAction *a=enc->addAction(name);connect(a,&QAction::triggered,this,[this,name](){bp::Document d=doc;d.encoding=name;QByteArray b;QString error;if(!bp::encode(d,b,&error)){QMessageBox::warning(this,"BunnyPad",error);return;}doc.encoding=name;edit->document()->setModified(true);updateStatus();});}
 QMenu *ends=format->addMenu(trKey("line_ending"));QStringList labels;labels<<"LF"<<"CRLF"<<"CR";QStringList values;values<<"\n"<<"\r\n"<<"\r";
 for(int i=0;i<labels.size();++i){QString val=values.at(i);QAction *a=ends->addAction(labels.at(i));connect(a,&QAction::triggered,this,[this,val](){doc.ending=val;edit->document()->setModified(true);updateStatus();});}
 QMenu *view=menuBar()->addMenu(trKey("view"));
 QAction *status=action(view,"statusbar",QKeySequence(),[this](){bool b=!statusBar()->isVisible();statusBar()->setVisible(b);prefs.setValue("statusbar",b);});status->setCheckable(true);status->setChecked(prefs.value("statusbar",true).toBool());
 QAction *bar=action(view,"toolbar",QKeySequence(),[this](){bool b=!tools->isVisible();tools->setVisible(b);prefs.setValue("toolbar",b);});bar->setCheckable(true);bar->setChecked(prefs.value("toolbar",true).toBool());
 action(view,"zoom_in",QKeySequence::ZoomIn,[this](){edit->zoomIn();prefs.setValue("font",edit->font().toString());});action(view,"zoom_out",QKeySequence::ZoomOut,[this](){edit->zoomOut();prefs.setValue("font",edit->font().toString());});
 action(view,"preferences",QKeySequence(),[this](){preferences();});
 QMenu *t=menuBar()->addMenu(trKey("tools"));action(t,"downloads",QKeySequence(),[this](){downloads();});action(t,"plugins",QKeySequence(),[this](){pluginManager();});
 pluginMenu=t->addMenu(trKey("plugin_actions"));
 QMenu *h=menuBar()->addMenu(trKey("help"));action(h,"about",QKeySequence(),[this](){about();},"info");
 action(h,"system_info",QKeySequence(),[this](){dialog(trKey("system_info"),QSysInfo::prettyProductName()+"\n"+QSysInfo::currentCpuArchitecture()+"\nQt "+qVersion()+"\n"+QCoreApplication::applicationDirPath());});
 action(h,"credits",QKeySequence(),[this](){credits();},"team");action(h,"cake",QKeySequence(),[this](){cake();},"cake");
 action(h,"support",QKeySequence(),[this](){support();},"support");
 action(h,"updates",QKeySequence(),[this](){QDesktopServices::openUrl(QUrl("https://github.com/GSYT-Productions/BunnyPad-SRC/releases"));},"update");
}
void Window::recent(){
 recentMenu->clear();foreach(QString p,prefs.value("recent").toStringList()){QAction *a=recentMenu->addAction(p);connect(a,&QAction::triggered,this,[this,p](){open(p);});}
 recentMenu->addSeparator();QAction *clear=recentMenu->addAction(trKey("clear_history"));connect(clear,&QAction::triggered,this,[this](){prefs.remove("recent");recent();});
}
void Window::remember(const QString &p){QStringList a=prefs.value("recent").toStringList();a.removeAll(p);a.prepend(p);while(a.size()>10)a.removeLast();prefs.setValue("recent",a);prefs.setValue("directory",QFileInfo(p).absolutePath());recent();}
bool Window::maybeSave(){
 if(!edit->document()->isModified())return true;
 QMessageBox::StandardButton b=QMessageBox::question(this,"BunnyPad",trKey("unsaved"),QMessageBox::Save|QMessageBox::Discard|QMessageBox::Cancel,QMessageBox::Cancel);
 return b==QMessageBox::Discard||(b==QMessageBox::Save&&save());
}
bool Window::save(bool as){
 bp::Document d=doc;d.text=edit->toPlainText();
 if(as||d.path.isEmpty()){d.path=QFileDialog::getSaveFileName(this,trKey("save"),d.path.isEmpty()?prefs.value("directory").toString():d.path);if(d.path.isEmpty())return false;}
 QString error;if(!bp::save(d,&error)){QMessageBox::critical(this,trKey("save"),error);return false;}
 doc=d;edit->document()->setModified(false);remember(doc.path);foreach(BunnyPadPlugin *p,plugins)p->saved(doc.path);
 if(!recoveryPath.isEmpty())QFile::remove(recoveryPath);updateStatus();return true;
}
bool Window::open(const QString &p){
 bp::Document d;QString error;if(!bp::read(p,d,&error)){QMessageBox::warning(this,trKey("open"),error);return false;}
 if(!maybeSave())return false;
 doc=d;edit->setPlainText(d.text);edit->document()->setModified(false);remember(doc.path);
 foreach(BunnyPadPlugin *plug,plugins)plug->opened(doc.path);
 if(!recoveryPath.isEmpty())QFile::remove(recoveryPath);updateStatus();return true;
}
void Window::openArgument(const QString &p){open(p);}
void Window::newDocument(){if(!maybeSave())return;doc=bp::Document();edit->clear();edit->document()->setModified(false);if(!recoveryPath.isEmpty())QFile::remove(recoveryPath);updateStatus();}
void Window::updateStatus(){
 setWindowTitle((doc.path.isEmpty()?trKey("untitled"):QFileInfo(doc.path).fileName())+(edit->document()->isModified()?" *":"")+" | BunnyPad");
 QTextCursor c=edit->textCursor();QString end=doc.ending=="\r\n"?"CRLF":doc.ending=="\r"?"CR":"LF";
 statusBar()->showMessage(QString("%1 %2   %3 %4   |   %5   %6").arg(trKey("line")).arg(c.blockNumber()+1).arg(trKey("column")).arg(c.positionInBlock()+1).arg(doc.encoding,end));
}
void Window::snapshot(){
 if(recoveryPath.isEmpty()||!edit->document()->isModified())return;
 doc.text=edit->toPlainText();QString error;if(!bp::saveSession(recoveryPath,doc,&error)&&!recoveryWarned){recoveryWarned=true;QMessageBox::warning(this,trKey("recovery"),error);}
}
void Window::recover(){
 if(!QFile::exists(recoveryPath))return;
 bp::Document d;QString error;if(!bp::loadSession(recoveryPath,d,&error)){QMessageBox::warning(this,trKey("recovery"),error);return;}
 if(QMessageBox::question(this,trKey("recovery"),trKey("restore"),QMessageBox::Yes|QMessageBox::No,QMessageBox::Yes)==QMessageBox::Yes){doc=d;edit->setPlainText(d.text);edit->document()->setModified(true);}
 else QFile::remove(recoveryPath);
}
void Window::closeEvent(QCloseEvent *e){
 if(!maybeSave()){e->ignore();return;}recoveryTimer.stop();prefs.setValue("geometry",saveGeometry());prefs.setValue("font",edit->font().toString());prefs.sync();
 if(!recoveryPath.isEmpty())QFile::remove(recoveryPath);e->accept();
}
void Window::applyTheme(){
 QString t=prefs.value("theme","system").toString();QPalette p=systemPalette;
 if(t=="dark"){
  p.setColor(QPalette::Window,QColor("#24272b"));p.setColor(QPalette::WindowText,QColor("#eeeeee"));
  p.setColor(QPalette::Base,QColor("#191c20"));p.setColor(QPalette::AlternateBase,QColor("#24272b"));p.setColor(QPalette::Text,QColor("#eeeeee"));
  p.setColor(QPalette::Button,QColor("#30353b"));p.setColor(QPalette::ButtonText,QColor("#eeeeee"));
  p.setColor(QPalette::Highlight,QColor("#347d9e"));p.setColor(QPalette::HighlightedText,Qt::white);
  p.setColor(QPalette::Disabled,QPalette::Text,QColor("#8e939a"));p.setColor(QPalette::Disabled,QPalette::ButtonText,QColor("#8e939a"));
 }else if(t=="light"){
  p.setColor(QPalette::Window,QColor("#f2f0e9"));p.setColor(QPalette::WindowText,Qt::black);
  p.setColor(QPalette::Base,QColor("#fffef9"));p.setColor(QPalette::AlternateBase,QColor("#eeece5"));p.setColor(QPalette::Text,Qt::black);
  p.setColor(QPalette::Button,QColor("#e7e4db"));p.setColor(QPalette::ButtonText,Qt::black);p.setColor(QPalette::Highlight,QColor("#347d9e"));p.setColor(QPalette::HighlightedText,Qt::white);
 }qApp->setPalette(p);
}
void Window::preferences(){
 QDialog d(this);d.setWindowTitle(trKey("preferences"));QFormLayout l(&d);
 QComboBox theme;theme.addItems(QStringList()<<"system"<<"light"<<"dark");theme.setCurrentText(prefs.value("theme","system").toString());l.addRow(trKey("theme"),&theme);
 QComboBox lang;lang.addItems(QStringList()<<"system"<<"en"<<"de"<<"es");lang.setCurrentText(prefs.value("locale","system").toString());l.addRow(trKey("language"),&lang);
 QSpinBox seconds;seconds.setRange(5,300);seconds.setValue(prefs.value("recovery_seconds",15).toInt());l.addRow(trKey("recovery_seconds"),&seconds);
 QLabel note(trKey("language_restart"));note.setWordWrap(true);l.addRow(&note);
 QDialogButtonBox buttons(QDialogButtonBox::Ok|QDialogButtonBox::Cancel);l.addRow(&buttons);
 connect(&buttons,&QDialogButtonBox::accepted,&d,&QDialog::accept);connect(&buttons,&QDialogButtonBox::rejected,&d,&QDialog::reject);
 if(d.exec()==QDialog::Accepted){prefs.setValue("theme",theme.currentText());prefs.setValue("locale",lang.currentText());prefs.setValue("recovery_seconds",seconds.value());recoveryTimer.setInterval(seconds.value()*1000);applyTheme();}
}
void Window::showFind(){findBar->show();query->setFocus();query->selectAll();}
bool Window::find(bool backwards){
 if(query->text().isEmpty()){findState->clear();return false;}
 QRegularExpression re(regex->isChecked()?query->text():QRegularExpression::escape(query->text()));
 if(!caseSensitive->isChecked())re.setPatternOptions(QRegularExpression::CaseInsensitiveOption);
 if(!re.isValid()){findState->setText(re.errorString());return false;}
 QTextDocument::FindFlags flags;if(backwards)flags|=QTextDocument::FindBackward;
 QTextCursor from=edit->textCursor();QTextCursor c=edit->document()->find(re,from,flags);
 if(c.isNull()){from.movePosition(backwards?QTextCursor::End:QTextCursor::Start);c=edit->document()->find(re,from,flags);}
 if(c.isNull()){findState->setText(trKey("not_found"));return false;}
 edit->setTextCursor(c);edit->ensureCursorVisible();findState->clear();return true;
}
void Window::replaceOne(){
 // Always find using the current query; never replace an unrelated selection.
 if(!find())return;QTextCursor c=edit->textCursor();c.insertText(replacement->text());edit->setTextCursor(c);
}
void Window::replaceAll(){
 if(query->text().isEmpty())return;
 QRegularExpression re(regex->isChecked()?query->text():QRegularExpression::escape(query->text()));
 if(!caseSensitive->isChecked())re.setPatternOptions(QRegularExpression::CaseInsensitiveOption);
 if(!re.isValid()){findState->setText(re.errorString());return;}
 // Match original text once, apply edits backwards. Zero-width and self-containing replacements terminate.
 QString text=edit->toPlainText();QList<QPair<int,int> > matches;
 QRegularExpressionMatchIterator it=re.globalMatch(text);
 while(it.hasNext()){QRegularExpressionMatch m=it.next();matches.append(qMakePair(int(m.capturedStart()),int(m.capturedLength())));}
 QTextCursor c(edit->document());c.beginEditBlock();
 for(int i=matches.size()-1;i>=0;--i){c.setPosition(matches[i].first);c.setPosition(matches[i].first+matches[i].second,QTextCursor::KeepAnchor);c.insertText(replacement->text());}
 c.endEditBlock();findState->setText(QString::number(matches.size()));
}
void Window::printDocument(bool pdf){
 QPrinter p(QPrinter::HighResolution);
 if(pdf){QString path=QFileDialog::getSaveFileName(this,trKey("pdf"),QString(),"PDF (*.pdf)");if(path.isEmpty())return;p.setOutputFormat(QPrinter::PdfFormat);p.setOutputFileName(path);}
 else {QPrintDialog d(&p,this);if(d.exec()!=QDialog::Accepted)return;}
 edit->document()->print(&p);if(p.printerState()==QPrinter::Error)QMessageBox::critical(this,trKey("print"),trKey("print_error"));
}
void Window::dialog(const QString &title,const QString &text,const QString &icon,const std::function<void()> &click){
 QDialog d(this);d.setWindowTitle(title);QVBoxLayout l(&d);
 QPushButton logo;logo.setFlat(true);logo.setIcon(QIcon(":/"+(icon.isEmpty()?QString("branding/bunnypad"):icon)+".png"));logo.setIconSize(QSize(96,96));l.addWidget(&logo,0,Qt::AlignHCenter);
 if(click)connect(&logo,&QPushButton::clicked,&d,[click](){click();});else logo.setEnabled(false);
 QLabel body(text);body.setTextFormat(Qt::PlainText);body.setWordWrap(true);body.setTextInteractionFlags(Qt::TextSelectableByMouse);l.addWidget(&body);
 QDialogButtonBox b(QDialogButtonBox::Ok);l.addWidget(&b);connect(&b,&QDialogButtonBox::accepted,&d,&QDialog::accept);d.resize(440,260);d.exec();
}
void Window::about(){
 QStringList phrases;phrases<<"Hopping past opinions"<<"pet the bunny"<<"Please donate chocolate =)"<<"This copy of BunnyPad is ae compatible"<<"see: brains cannot be decompiled ^"<<"Feel free to check out CharaROM!"<<"I make BunnyPad run on everything because I think I can. And because I 'can', I 'have to'.";
 dialog(trKey("about"),QString::fromUtf8("BunnyPad™\n")+edition()+"\nQt "+qVersion()+"\n\n"+trKey("description")+"\n\nCopyright 2023-2026 GSYT Productions, LLC\nCopyright 2024-2026 The BunnyPad Contributors\nApache License 2.0\n\n"+phrases.at(int(QDateTime::currentMSecsSinceEpoch()%phrases.size())));
}
void Window::credits(){
 dialog(trKey("credits"),"Chara: Lead Developer\nPBbunnypower: Main icon designer\nH34TW4V3: Encoding and line-ending logic\nKat: C++ rewrite","branding/gsyt",[this](){
  dialog("BunnyPad","'I'm not playing by the rules if they were made by you'","branding/bunnypad",[this](){dialog(trKey("snails"),QString(500,'@'));});
 });
}
void Window::cake(){
 dialog(trKey("cake"),trKey("cake_text"),"icons/nocake",[this](){dialog(trKey("momentum"),trKey("momentum_text"));});
}
void Window::support(){
 QDialog d(this);d.setWindowTitle(trKey("support"));QVBoxLayout l(&d);
 const char *urls[]={"http://bunnypad.eclipse.cx/","https://t.me/bunnypaddev","https://chararom.xyz","https://throne.com/bunnypad"};
 for(int i=0;i<4;++i){QString u=QString::fromLatin1(urls[i]);QPushButton *b=new QPushButton(u);l.addWidget(b);connect(b,&QPushButton::clicked,&d,[u](){QDesktopServices::openUrl(QUrl(u));});}
 QDialogButtonBox b(QDialogButtonBox::Close);l.addWidget(&b);connect(&b,&QDialogButtonBox::rejected,&d,&QDialog::reject);d.exec();
}
void Window::downloads(){
 QDialog d(this);d.setWindowTitle(trKey("downloads"));QVBoxLayout l(&d);
 const char *names[]={"Latest Stable Release","Latest Stable Source","BunnyPad Donation","Customizer","Tech Stuff Website","CharaROM Download","Donate to Tech Stuff","Join the Legacy Enthusiasm Discord"};
 const char *urls[]={"https://garrystraityt.itch.io/bunnypad","https://github.com/GSYT-Productions/BunnyPad-SRC/","https://throne.com/bunnypad","https://gsyt-productions.github.io/BunnyPadCustomizer/","https://teknixstuff.com","https://github.com/chararomandroid","https://teknixstuff.com/Network/Donate/","https://discord.gg/QKnmynMYjy"};
 for(int i=0;i<8;++i){QString u=QString::fromLatin1(urls[i]);QPushButton *b=new QPushButton(QString::fromLatin1(names[i]));l.addWidget(b);connect(b,&QPushButton::clicked,&d,[u](){QDesktopServices::openUrl(QUrl(u));});}
 QLCDNumber lcd;lcd.display(2026);l.addWidget(&lcd);QDialogButtonBox b(QDialogButtonBox::Close);l.addWidget(&b);connect(&b,&QDialogButtonBox::rejected,&d,&QDialog::reject);d.exec();
}

// Plugins execute native code with the user's full privileges. Metadata is read without loading.
static QString pluginDir(){return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)+"/plugins";}
void Window::loadPlugins(){
 if(!prefs.value("plugins/enabled",false).toBool())return;
 QDir dir(pluginDir());dir.mkpath(".");
 foreach(QString name,dir.entryList(QDir::Files|QDir::NoSymLinks)){
  QString path=dir.absoluteFilePath(name);
  if(QLibrary::isLibrary(path)&&bp::trusted(prefs,path))enablePlugin(path,false);
 }
}
bool Window::enablePlugin(const QString &path,bool interactive){
 QFileInfo info(path);
 if(info.isSymLink()||info.absolutePath()!=QDir(pluginDir()).absolutePath())return false;
 if(!QLibrary::isLibrary(path))return false;
 QString before=bp::hashFile(path);if(before.isEmpty())return false;
 QPluginLoader *loader=new QPluginLoader(info.absoluteFilePath(),this);
 QJsonObject meta=loader->metaData();
 QJsonObject manifest=meta["MetaData"].toObject();
 if(meta["IID"].toString()!=BunnyPadPlugin_iid||manifest["api"].toInt()!=1||manifest["name"].toString().isEmpty()){
  if(interactive)QMessageBox::warning(this,trKey("plugins"),trKey("invalid_plugin"));delete loader;return false;
 }
 if(!bp::trusted(prefs,path)){
  if(!interactive){delete loader;return false;}
  QFile file(path);if(!file.open(QIODevice::ReadOnly)||file.size()>128*1024*1024){delete loader;return false;}
  bp::Scan scan=bp::scanBinary(file.readAll());file.close();
  QMessageBox warning(QMessageBox::Warning,trKey("plugin_warning"),trKey("plugin_warning_text"),QMessageBox::Yes|QMessageBox::Cancel,this);
  warning.setTextFormat(Qt::PlainText);warning.setDefaultButton(QMessageBox::Cancel);
  warning.setInformativeText(QString::fromUtf8(QJsonDocument(manifest).toJson())+"\nSHA-256: "+before+"\n"+scan.format+"\n"+(scan.flags.isEmpty()?trKey("no_flags"):scan.flags.join("\n")));
  if(warning.exec()!=QMessageBox::Yes){delete loader;return false;}
  if(bp::hashFile(path)!=before){QMessageBox::warning(this,trKey("plugins"),trKey("plugin_changed"));delete loader;return false;}
  bp::trust(prefs,path,before);
 }
 // Recheck immediately before loading; native dependencies and same-user races cannot be sandboxed here.
 if(bp::hashFile(path)!=before){delete loader;return false;}
 QObject *object=loader->instance();BunnyPadPlugin *plugin=qobject_cast<BunnyPadPlugin*>(object);
 if(!plugin||plugin->apiVersion()!=1){
  if(interactive)QMessageBox::warning(this,trKey("plugins"),loader->errorString());loader->unload();delete loader;return false;
 }
 plugins.append(plugin);
 QStringList names=plugin->actions();
 for(int i=0;i<names.size();++i){QAction *a=pluginMenu->addAction(manifest["name"].toString()+": "+names[i]);connect(a,&QAction::triggered,this,[this,plugin,i](){
  QString result=plugin->transform(i,edit->toPlainText());bp::Document d=doc;d.text=result;QByteArray b;QString error;
  if(!bp::encode(d,b,&error)){QMessageBox::warning(this,trKey("plugins"),error);return;}
  QTextCursor c(edit->document());c.select(QTextCursor::Document);c.insertText(result);
 });}
 return true;
}
void Window::pluginManager(){
 QDialog d(this);d.setWindowTitle(trKey("plugins"));QVBoxLayout layout(&d);
 QLabel description(trKey("plugin_description")+"\n"+pluginDir());description.setWordWrap(true);description.setTextInteractionFlags(Qt::TextSelectableByMouse);layout.addWidget(&description);
 QCheckBox enabled(trKey("enable_plugins"));enabled.setChecked(prefs.value("plugins/enabled",false).toBool());layout.addWidget(&enabled);
 QLabel restart(trKey("plugin_restart"));restart.setWordWrap(true);layout.addWidget(&restart);
 QListWidget list;QDir dir(pluginDir());dir.mkpath(".");
 foreach(QString name,dir.entryList(QDir::Files|QDir::NoSymLinks)){QString path=dir.absoluteFilePath(name);if(!QLibrary::isLibrary(path))continue;
  QListWidgetItem *item=new QListWidgetItem(name+(bp::trusted(prefs,path)?" [pinned]":" [untrusted]"),&list);item->setData(Qt::UserRole,path);
 }layout.addWidget(&list);
 QPushButton inspect(trKey("inspect_plugin"));layout.addWidget(&inspect);
 connect(&inspect,&QPushButton::clicked,&d,[this,&list,&enabled](){
  if(!enabled.isChecked()||!list.currentItem())return;
  QString p=list.currentItem()->data(Qt::UserRole).toString();
  // Approval applies next launch, avoiding duplicate actions / unloading running code.
  QString h=bp::hashFile(p);QPluginLoader loader(p);QJsonObject metadata=loader.metaData();
  if(metadata["IID"].toString()!=BunnyPadPlugin_iid||metadata["MetaData"].toObject()["api"].toInt()!=1){QMessageBox::warning(this,trKey("plugins"),trKey("invalid_plugin"));return;}
  QFile f(p);if(!f.open(QIODevice::ReadOnly)||f.size()>128*1024*1024)return;
  bp::Scan scan=bp::scanBinary(f.readAll());f.close();
  QMessageBox w(QMessageBox::Warning,trKey("plugin_warning"),trKey("plugin_warning_text"),QMessageBox::Yes|QMessageBox::Cancel,this);w.setDefaultButton(QMessageBox::Cancel);w.setTextFormat(Qt::PlainText);
  w.setInformativeText(QString::fromUtf8(QJsonDocument(metadata["MetaData"].toObject()).toJson())+"\nSHA-256: "+h+"\n"+scan.format+"\n"+(scan.flags.isEmpty()?trKey("no_flags"):scan.flags.join("\n")));
  if(w.exec()==QMessageBox::Yes&&bp::hashFile(p)==h){bp::trust(prefs,p,h);list.currentItem()->setText(QFileInfo(p).fileName()+" [pinned]");}
 });
 QPushButton revoke(trKey("revoke_plugin"));layout.addWidget(&revoke);
 connect(&revoke,&QPushButton::clicked,&d,[this,&list](){if(!list.currentItem())return;bp::trust(prefs,list.currentItem()->data(Qt::UserRole).toString(),QString());list.currentItem()->setText(QFileInfo(list.currentItem()->data(Qt::UserRole).toString()).fileName()+" [untrusted]");});
 QDialogButtonBox buttons(QDialogButtonBox::Close);layout.addWidget(&buttons);
 connect(&buttons,&QDialogButtonBox::rejected,&d,&QDialog::reject);d.exec();prefs.setValue("plugins/enabled",enabled.isChecked());
}
