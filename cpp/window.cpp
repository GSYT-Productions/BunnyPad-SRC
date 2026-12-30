// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "window.h"
#include <QtMath>
#include <QSet>
#include <QGroupBox>
#include <QStorageInfo>
#include <QScreen>
#include <QGuiApplication>
#include "builtin_languages.h"
#include <QDesktopServices>
#include <QStyleFactory>
#include <QStyle>
#include <QStyleHints>
#include <QTextBlock>
#include <QRegularExpression>
#include <functional>
// The worker owns an immutable, implicitly shared QString snapshot only.
// No QTextDocument or widget is accessed from its thread.
class SaveWorker:public QThread {
public:
 bp::Document document;
 QString error,fingerprint;
 bool ok;
 explicit SaveWorker(const bp::Document &d):document(d),ok(false){}
 void run(){ok=bp::save(document,&error,&fingerprint);}
};
static QString edition(){
#if defined(BUNNYPAD_LEGACY_EDITION) || QT_VERSION < QT_VERSION_CHECK(5, 7, 0)
 return "Legacy Edition";
#elif QT_VERSION < QT_VERSION_CHECK(6, 0, 0)
 return "Qt 5 Edition";
#else
 return "Qt 6 Edition";
#endif
}
static const bp::Strings *activeStrings=0;
static QString S(const QString &k){return activeStrings?activeStrings->get(k):k;}
QString Window::trKey(const QString &k)const{return strings.get(k);}
static QString appDataDir(){
 // One location on every OS: ~/.bunnypad (QDir::homePath()/.bunnypad), same as the Python edition.
 // BUNNYPAD_HOME overrides it for tests and portable use.
 QByteArray over=qgetenv("BUNNYPAD_HOME");
 if(!over.isEmpty())return QDir::cleanPath(QString::fromLocal8Bit(over));
 return QDir::homePath()+"/.bunnypad";
}
static void copyTree(const QString &from,const QString &to){
 QDir().mkpath(to);QDir d(from);
 foreach(QFileInfo i,d.entryInfoList(QDir::NoDotAndDotDot|QDir::AllEntries|QDir::System|QDir::Hidden)){
  if(i.isSymLink()||i.fileName()=="session.lock")continue;
  QString t=to+"/"+i.fileName();
  if(i.isDir())copyTree(i.absoluteFilePath(),t);
  else if(!QFileInfo(t).exists())QFile::copy(i.absoluteFilePath(),t);
 }
}
static QString settingsFilePath(){
 QString dir=appDataDir(),conf=dir+"/BunnyPad.conf";QDir().mkpath(dir);
 if(qgetenv("BUNNYPAD_HOME").isEmpty()&&!QFileInfo(dir+"/.migrated").exists()){
  // One-time copy from the old Qt standard locations. Old files are left in place.
  QString data=QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)+"/BunnyPad";
  QString cfg=QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)+"/BunnyPad/BunnyPad.conf";
  if(QFileInfo(data+"/BunnyPad").isDir())copyTree(data+"/BunnyPad",dir);
  if(QFileInfo(data).isDir())copyTree(data,dir);
  if(!QFileInfo(conf).exists()&&QFileInfo(cfg).isFile())QFile::copy(cfg,conf);
  QFile m(dir+"/.migrated");if(m.open(QIODevice::WriteOnly))m.write("1\n");
 }
 return conf;
}
QAction *Window::action(QMenu *m,const QString &k,const QKeySequence &s,const std::function<void()> &fn,const QString &icon){
 QAction *a=m->addAction(trKey(k));a->setShortcut(s);
 if(!icon.isEmpty())a->setIcon(QIcon(":/icons/"+icon+".png"));
 connect(a,&QAction::triggered,this,[fn](bool){fn();});return a;
}
Window::Window():prefs(settingsFilePath(),QSettings::IniFormat),highlighter(0),languagePicker(0),tabs(0),cur(0),tabsOn(false),newTabAction(0),closeTabAction(0),closeOthersAction(0),nextTabAction(0),previousTabAction(0),edit(0),tools(0),sessionLock(0),systemPalette(qApp->palette()),recoveryWarned(false),lastSaveUiMs(0),lastSaveTotalMs(0),lastSaveOk(false){
 QString error;QString locale=prefs.value("locale","system").toString();if(locale=="system")locale=QLocale::system().name();
 if(!strings.load(":/res",locale,&error))qWarning("%s",qPrintable(error));
 activeStrings=&strings;
 setWindowIcon(QIcon(":/branding/bunnypad.png"));resize(900,650);
 QWidget *center=new QWidget;QVBoxLayout *v=new QVBoxLayout(center);v->setContentsMargins(0,0,0,0);v->setSpacing(0);
 findBar=new QWidget;QHBoxLayout *f=new QHBoxLayout(findBar);
 query=new QLineEdit;replacement=new QLineEdit;query->setPlaceholderText(trKey("find_label"));replacement->setPlaceholderText(trKey("replace"));query->setAccessibleName(trKey("find_label"));replacement->setAccessibleName(trKey("replace"));
 regex=new QCheckBox(trKey("regex"));caseSensitive=new QCheckBox(trKey("case_sensitive"));findState=new QLabel;
 f->addWidget(query);f->addWidget(replacement);f->addWidget(regex);f->addWidget(caseSensitive);
 auto button=[&](const QString &k,const std::function<void()> &fn){QPushButton *b=new QPushButton(trKey(k));f->addWidget(b);connect(b,&QPushButton::clicked,this,[fn](){fn();});};
 button("previous",[this](){find(true);});button("next",[this](){find();});button("replace",[this](){replaceOne();});button("replace_all",[this](){replaceAll();});button("close",[this](){findBar->hide();edit->setFocus();});
 tabs=new DocTabs;tabs->setMovable(true);tabs->setDocumentMode(true);
 f->addWidget(findState);findBar->hide();v->addWidget(findBar);v->addWidget(tabs);setCentralWidget(center);
 connect(query,&QLineEdit::returnPressed,this,[this](){find();});
 connect(tabs,&QTabWidget::currentChanged,this,[this](int i){DocView *w=viewAt(i);if(w)setCurrent(w);});
 connect(tabs,&QTabWidget::tabCloseRequested,this,[this](int i){closeTab(viewAt(i));});
 connect(tabs->bar(),&QTabBar::tabMoved,this,[this](int,int){snapshot();});
 tabs->bar()->installEventFilter(this);
 tabs->bar()->setContextMenuPolicy(Qt::CustomContextMenu);
 connect(tabs->bar(),&QWidget::customContextMenuRequested,this,[this](const QPoint &p){
  DocView *target=viewAt(tabs->bar()->tabAt(p));if(!target||!tabsOn)return;
  QMenu menu;QAction *close=menu.addAction(trKey("close_tab"));QAction *others=menu.addAction(trKey("close_other_tabs"));
  QAction *chosen=menu.exec(tabs->bar()->mapToGlobal(p));
  if(chosen==close)closeTab(target);else if(chosen==others)closeOthers(target);
 });
 addView();
 menus();tabMenus();offerLanguages(builtinLanguages());
 tabsOn=prefs.value("tabs_enabled",false).toBool();applyTabs(tabsOn);
 applyTheme();restoreGeometry(prefs.value("geometry").toByteArray());
 tools->setVisible(prefs.value("toolbar",true).toBool());statusBar()->setVisible(prefs.value("statusbar",true).toBool());
 QString dir=appDataDir();QDir().mkpath(dir);
 recoveryPath=dir+"/recovery.json";sessionLock=new QLockFile(dir+"/session.lock");
 if(!sessionLock->tryLock(0)){recoveryPath.clear();QMessageBox::warning(this,trKey("app_name"),trKey("recovery_locked"));}
 else recover();
 connect(&recoveryTimer,&QTimer::timeout,this,&Window::snapshot);
 connect(qApp,&QGuiApplication::applicationStateChanged,this,[this](Qt::ApplicationState state){if(state==Qt::ApplicationActive){foreach(DocView *x,views)x->diskTimer.start();}});
 recoveryTimer.start(qBound(5,prefs.value("recovery_seconds",15).toInt(),300)*1000);
 updateStatus();loadPlugins();selectLanguage();
}
Window::~Window(){foreach(DocView *x,views)if(x->saveWorker){x->saveWorker->wait();delete x->saveWorker;x->saveWorker=0;}delete sessionLock;}
DocView *Window::addView(){
 DocView *v=new DocView(this);
 v->edit=new Editor(tabs);v->edit->setAccessibleName(trKey("document"));
 QFont font;font.fromString(prefs.value("font",QFont("Monospace",11).toString()).toString());v->edit->setFont(font);
 v->edit->setLineWrapMode(prefs.value("wrap",true).toBool()?QPlainTextEdit::WidgetWidth:QPlainTextEdit::NoWrap);
 v->highlighter=new RuleHighlighter(v->edit->document(),v->edit);
 v->diskTimer.setSingleShot(true);v->diskTimer.setInterval(250);
 connect(v->edit,&Editor::fileDropped,this,[this](const QString &path){open(path);});
 connect(v->edit,&Editor::zoomRequested,this,&Window::zoom);
 connect(v->edit,&QPlainTextEdit::selectionChanged,this,[this,v](){if(v==cur)updateStatus();});
 connect(v->edit,&QPlainTextEdit::cursorPositionChanged,this,[this,v](){if(v==cur)updateStatus();});
 connect(v->edit->document(),&QTextDocument::contentsChanged,this,[v](){++v->editGeneration;});
 connect(v->edit->document(),&QTextDocument::modificationChanged,this,[this,v](bool){updateTab(v);if(v==cur)updateStatus();});
 connect(v->highlighter,&RuleHighlighter::limited,this,[this,v](){v->highlightLimited=true;QPointer<DocView> guard(v);QTimer::singleShot(0,this,[this,guard](){if(guard&&guard==cur)updateStatus();});});
 connect(&v->diskWatcher,&QFileSystemWatcher::fileChanged,this,[v](const QString &){v->diskTimer.start();});
 connect(&v->diskWatcher,&QFileSystemWatcher::directoryChanged,this,[v](const QString &){v->diskTimer.start();});
 connect(&v->diskTimer,&QTimer::timeout,this,[this,v](){checkDisk(v);});
 views.append(v);
 tabs->addTab(v->edit,trKey("untitled"));
 return v;
}
DocView *Window::viewFor(QWidget *w)const{foreach(DocView *x,views)if(x->edit==w)return x;return 0;}
DocView *Window::viewAt(int i)const{return i<0||i>=tabs->count()?0:viewFor(tabs->widget(i));}
QList<DocView*> Window::orderedViews()const{QList<DocView*> r;for(int i=0;i<tabs->count();++i){DocView *x=viewAt(i);if(x)r.append(x);}return r;}
void Window::setCurrent(DocView *v){
 if(!v||(cur==v&&edit==v->edit))return;
 cur=v;edit=v->edit;highlighter=v->highlighter;
 QFont font;font.fromString(prefs.value("font",QFont("Monospace",11).toString()).toString());if(edit->font()!=font)edit->setFont(font);
 edit->setLineWrapMode(prefs.value("wrap",true).toBool()?QPlainTextEdit::WidgetWidth:QPlainTextEdit::NoWrap);
 if(tabs->currentWidget()!=v->edit)tabs->setCurrentWidget(v->edit);
 if(languagePicker){QSignalBlocker block(languagePicker);languagePicker->setCurrentIndex(qBound(0,v->language,languagePicker->count()-1));}
 updateBusy();updateStatus();
 if(v->diskPending){v->diskPending=false;v->diskTimer.start();}
 v->edit->setFocus();
}
void Window::updateTab(DocView *v){
 int i=tabs->indexOf(v->edit);if(i<0)return;
 QString name=v->doc.path.isEmpty()?trKey("untitled"):QFileInfo(v->doc.path).fileName();name.replace("&","&&");
 if(v->edit->document()->isModified())name+=" *";
 tabs->setTabText(i,name);tabs->setTabToolTip(i,v->doc.path);
}
void Window::updateBusy(){
 bool busy=cur&&cur->saveWorker;
 menuBar()->setEnabled(!busy);if(tools)tools->setEnabled(!busy);
}
DocView *Window::newTab(){
 if(views.size()>=bp::MaxSessionDocuments){statusBar()->showMessage(trKey("tab_limit"));return 0;}
 DocView *v=addView();setCurrent(v);updateTab(v);return v;
}
bool Window::closeTab(DocView *v){
 if(!v||!views.contains(v))return false;
 if(v->saveWorker||v->diskPrompt){statusBar()->showMessage(trKey("save_in_progress"));return false;}
 if(v->edit->document()->isModified()){setCurrent(v);if(!maybeSave())return false;}
 if(views.size()==1){
  v->doc=bp::Document();v->edit->clear();v->edit->document()->setModified(false);
  v->languagePath.clear();selectLanguage(v);watchDocument(v);updateTab(v);clearRecovery();updateStatus();return true;
 }
 int index=tabs->indexOf(v->edit);
 views.removeAll(v);
 v->diskTimer.stop();
 tabs->removeTab(index);
 DocView *next=viewFor(tabs->currentWidget());
 if(next)setCurrent(next);
 v->edit->deleteLater();v->deleteLater();
 clearRecovery();updateStatus();return true;
}
bool Window::closeOthers(DocView *keep){
 foreach(DocView *x,orderedViews())if(x!=keep&&!closeTab(x))return false;
 return true;
}
void Window::cycleTab(int delta){
 int count=tabs->count();if(count<2)return;
 tabs->setCurrentIndex((tabs->currentIndex()+delta+count)%count);
}
void Window::applyTabs(bool on){
 tabsOn=on;tabs->bar()->setVisible(on);tabs->setTabsClosable(on);
 QAction *list[]={newTabAction,closeTabAction,closeOthersAction,nextTabAction,previousTabAction};
 for(unsigned i=0;i<sizeof(list)/sizeof(list[0]);++i)if(list[i]){list[i]->setVisible(on);list[i]->setEnabled(on);}
}
// Returns true when the change is deferred because several tabs are open.
bool Window::setTabsPreference(bool on){
 prefs.setValue("tabs_enabled",on);
 if(on){applyTabs(true);return false;}
 if(views.size()>1)return true;
 applyTabs(false);return false;
}
void Window::tabMenus(){
 QMenu *file=0;
 foreach(QAction *a,menuBar()->actions())if(a->text()==trKey("file"))file=a->menu();
 if(!file&&!menuBar()->actions().isEmpty())file=menuBar()->actions().first()->menu();
 if(!file)return;
 file->addSeparator();
 newTabAction=action(file,"new_tab",QKeySequence("Ctrl+T"),[this](){newTab();});
 closeTabAction=action(file,"close_tab",QKeySequence("Ctrl+W"),[this](){closeTab(cur);});
 closeOthersAction=action(file,"close_other_tabs",QKeySequence(),[this](){closeOthers(cur);});
 nextTabAction=action(file,"next_tab",QKeySequence("Ctrl+Tab"),[this](){cycleTab(1);});
 previousTabAction=action(file,"previous_tab",QKeySequence("Ctrl+Shift+Tab"),[this](){cycleTab(-1);});
}
bool Window::eventFilter(QObject *object,QEvent *event){
 if(tabs&&object==tabs->bar()&&event->type()==QEvent::MouseButtonRelease){
  QMouseEvent *m=static_cast<QMouseEvent*>(event);
  if(m->button()==Qt::MiddleButton&&tabsOn){
#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
   int i=tabs->bar()->tabAt(m->position().toPoint());
#else
   int i=tabs->bar()->tabAt(m->pos());
#endif
   if(i>=0){closeTab(viewAt(i));return true;}
  }
 }
 return QMainWindow::eventFilter(object,event);
}
void Window::menus(){
 tools=addToolBar(trKey("toolbar"));tools->setObjectName("");connect(tools,&QToolBar::topLevelChanged,this,[this](bool floating){tools->setObjectName(floating?"FloatingWindow":"");tools->style()->unpolish(tools);tools->style()->polish(tools);tools->update();});tools->setIconSize(QSize(20,20));
 QMenu *file=menuBar()->addMenu(trKey("file"));
 tools->addAction(action(file,"new",QKeySequence::New,[this](){newDocument();},"new"));
 tools->addAction(action(file,"open",QKeySequence::Open,[this](){QString p=QFileDialog::getOpenFileName(this,trKey("open"),prefs.value("directory").toString());if(!p.isEmpty())open(p);},"open"));
 tools->addAction(action(file,"save",QKeySequence::Save,[this](){save(false,true);},"save"));
 action(file,"save_as_title",QKeySequence::SaveAs,[this](){save(true,true);},"saveas");
 recentMenu=file->addMenu(QIcon(":/icons/document.png"),trKey("recent"));recent();
 file->addSeparator();action(file,"pdf",QKeySequence(),[this](){printDocument(true);},"pdf");
 tools->addAction(action(file,"print",QKeySequence::Print,[this](){printDocument(false);},"printer"));
 file->addSeparator();action(file,"exit",QKeySequence::Quit,[this](){close();},"exit");
 QMenu *e=menuBar()->addMenu(trKey("edit"));
 QAction *aUndo=action(e,"undo",QKeySequence::Undo,[this](){edit->undo();},"undo");QAction *aRedo=action(e,"redo",QKeySequence::Redo,[this](){edit->redo();},"redo");e->addSeparator();
 QAction *aCut=action(e,"cut",QKeySequence::Cut,[this](){edit->cut();},"cut");QAction *aCopy=action(e,"copy",QKeySequence::Copy,[this](){edit->copy();},"copy");QAction *aPaste=action(e,"paste",QKeySequence::Paste,[this](){edit->paste();},"paste");
 action(e,"delete",QKeySequence::Delete,[this](){edit->textCursor().deleteChar();},"delete");
 action(e,"select_all",QKeySequence::SelectAll,[this](){edit->selectAll();},"selectall");e->addSeparator();
 action(e,"date_and_time",QKeySequence("F5"),[this](){edit->insertPlainText(QLocale().toString(QDateTime::currentDateTime(),QLocale::ShortFormat));},"datetime");
 QAction *aFind=action(e,"find_label",QKeySequence::Find,[this](){showFind();},"find");QAction *aReplace=action(e,"replace",QKeySequence("Ctrl+H"),[this](){showFind();replacement->setFocus();},"replace");
 action(e,"duplicate_line",QKeySequence("Ctrl+D"),[this](){edit->duplicateLine();},"copy");
 action(e,"move_line_up",QKeySequence("Alt+Up"),[this](){edit->moveLine(-1);},"arrow_up");
 action(e,"move_line_down",QKeySequence("Alt+Down"),[this](){edit->moveLine(1);},"arrow_down");
 action(e,"toggle_comment",QKeySequence("Ctrl+/"),[this](){int i=languagePicker->currentIndex();if(i>0&&i<=languages.size())edit->toggleComment(languages[i-1].lineComment);});
 action(e,"go_to_line_menu",QKeySequence("Ctrl+G"),[this](){bool ok;int n=QInputDialog::getInt(this,trKey("go_to_line_menu"),trKey("line"),1,1,edit->blockCount(),1,&ok);if(ok){edit->setTextCursor(QTextCursor(edit->document()->findBlockByNumber(n-1)));edit->centerCursor();}});
 QMenu *format=menuBar()->addMenu(trKey("format"));QAction *wrap=action(format,"word_wrap",QKeySequence(),[this](){bool w=edit->lineWrapMode()==QPlainTextEdit::NoWrap;edit->setLineWrapMode(w?QPlainTextEdit::WidgetWidth:QPlainTextEdit::NoWrap);prefs.setValue("wrap",w);});wrap->setCheckable(true);wrap->setChecked(prefs.value("wrap",true).toBool());
 QAction *aFont=action(format,"font",QKeySequence(),[this](){bool ok;QFont f=QFontDialog::getFont(&ok,edit->font(),this);if(ok){edit->setFont(f);prefs.setValue("font",f.toString());}},"font");
 QMenu *enc=format->addMenu(trKey("encoding"));
 foreach(QString name,QStringList()<<"utf-8"<<"utf-8-bom"<<"utf-16-le"<<"utf-16-be"<<"latin-1"){QAction *a=enc->addAction(name);connect(a,&QAction::triggered,this,[this,name](){bp::Document d=cur->doc;d.text=edit->toPlainText();d.encoding=name;QByteArray b;QString error;if(!bp::encode(d,b,&error)){QMessageBox::warning(this,trKey("app_name"),error);return;}cur->doc.encoding=name;edit->document()->setModified(true);updateStatus();});}
 QMenu *ends=format->addMenu(trKey("line_ending"));QStringList labels;labels<<"LF"<<"CRLF"<<"CR";QStringList values;values<<"\n"<<"\r\n"<<"\r";
 for(int i=0;i<labels.size();++i){QString val=values.at(i);QAction *a=ends->addAction(labels.at(i));connect(a,&QAction::triggered,this,[this,val](){cur->doc.ending=val;edit->document()->setModified(true);updateStatus();});}
 QMenu *view=menuBar()->addMenu(trKey("view"));
 languagePicker=new QComboBox;languagePicker->setAccessibleName(trKey("syntax_language"));
 languagePicker->addItem(trKey("plain_text"));statusBar()->addPermanentWidget(languagePicker);
 connect(languagePicker,static_cast<void(QComboBox::*)(int)>(&QComboBox::currentIndexChanged),this,&Window::changeLanguage);
 QAction *choose=action(view,"syntax_language",QKeySequence(),[this](){languagePicker->setFocus();languagePicker->showPopup();},"font");
 Q_UNUSED(choose);

 QAction *status=action(view,"statusbar",QKeySequence(),[this](){bool b=!statusBar()->isVisible();statusBar()->setVisible(b);prefs.setValue("statusbar",b);},"status");status->setCheckable(true);status->setChecked(prefs.value("statusbar",true).toBool());
 QAction *bar=action(view,"toolbar",QKeySequence(),[this](){bool b=!tools->isVisible();tools->setVisible(b);prefs.setValue("toolbar",b);},"toolbar");bar->setCheckable(true);bar->setChecked(prefs.value("toolbar",true).toBool());
 QAction *zoomIn=action(view,"zoom_in",QKeySequence::ZoomIn,[this](){zoom(1);},"find");
 zoomIn->setShortcuts(QList<QKeySequence>()<<QKeySequence::ZoomIn<<QKeySequence("Ctrl+="));
 action(view,"zoom_out",QKeySequence::ZoomOut,[this](){zoom(-1);},"find");
 action(view,"zoom_reset",QKeySequence("Ctrl+0"),[this](){QFont font=edit->font();font.setPointSize(11);edit->setFont(font);prefs.setValue("font",font.toString());},"replace");
 action(view,"preferences",QKeySequence(),[this](){preferences();},"info");
 action(view,"customize_theme",QKeySequence(),[this](){customizeTheme();},"cake");
 QMenu *t=menuBar()->addMenu(trKey("tools"));action(t,"download_options",QKeySequence(),[this](){downloads();},"share");action(t,"plugins",QKeySequence(),[this](){pluginManager();},"document");
 pluginMenu=t->addMenu(QIcon(":/icons/document.png"),trKey("plugin_actions"));{QAction *none=pluginMenu->addAction(trKey("no_plugins"));none->setObjectName("no_plugins");none->setEnabled(false);}
 QMenu *h=menuBar()->addMenu(trKey("help"));helpMenu=h;action(h,"about_bunnypad",QKeySequence(),[this](){about();},"info");
 action(h,"system_information",QKeySequence(),[this](){sysinfo();},"info");
 action(h,"credits",QKeySequence(),[this](){credits();},"team");QAction *aCake=action(h,"cake_d",QKeySequence(),[this](){cake();},"cake");
 tools->addSeparator();tools->addAction(aCut);tools->addAction(aCopy);tools->addAction(aPaste);tools->addSeparator();tools->addAction(aUndo);tools->addAction(aRedo);tools->addSeparator();tools->addAction(aFind);tools->addAction(aReplace);tools->addSeparator();tools->addAction(aFont);tools->addSeparator();tools->addAction(aCake);
 action(h,"support",QKeySequence(),[this](){support();},"support");
 action(h,"updates",QKeySequence(),[](){QDesktopServices::openUrl(QUrl("https://github.com/GSYT-Productions/BunnyPad-SRC/releases"));},"update");
}
void Window::recent(){
 recentMenu->clear();foreach(QString p,prefs.value("recent").toStringList().mid(0,10)){if(p.size()>32768||p.contains(QChar(0)))continue;QAction *a=recentMenu->addAction(p);connect(a,&QAction::triggered,this,[this,p](){open(p);});}
 recentMenu->addSeparator();QAction *clear=recentMenu->addAction(trKey("clear_history"));connect(clear,&QAction::triggered,this,[this](){prefs.remove("recent");recent();});
}
void Window::remember(const QString &p){QStringList a=prefs.value("recent").toStringList().mid(0,10);a.removeAll(p);a.prepend(p);while(a.size()>10)a.removeLast();prefs.setValue("recent",a);prefs.setValue("directory",QFileInfo(p).absolutePath());recent();}
bool Window::maybeSave(){
 if(cur->saveWorker){statusBar()->showMessage(trKey("save_in_progress"));return false;}
 if(!edit->document()->isModified())return true;
 QMessageBox::StandardButton b=QMessageBox::question(this,trKey("app_name"),trKey("unsaved"),QMessageBox::Save|QMessageBox::Discard|QMessageBox::Cancel,QMessageBox::Cancel);
 return b==QMessageBox::Discard||(b==QMessageBox::Save&&save());
}
bool Window::save(bool as,bool background){
 DocView *v=cur;
 if(v->saveWorker){statusBar()->showMessage(trKey("save_in_progress"));return false;}
 if(as||v->doc.path.isEmpty()){
  QString path=QFileDialog::getSaveFileName(this,trKey("save"),v->doc.path.isEmpty()?prefs.value("directory").toString():v->doc.path);
  if(path.isEmpty())return false;
  bp::Document pending=v->doc;pending.path=path;
  // Do not change the active path until the replacement succeeds.
  QElapsedTimer timer;timer.start();pending.text=v->edit->toPlainText();
  if(!approveOverwrite(path))return false;
  return startSave(v,pending,background,timer);
 }
 if(!approveOverwrite(v->doc.path))return false;
 QElapsedTimer timer;timer.start();bp::Document pending=v->doc;pending.text=v->edit->toPlainText();
 return startSave(v,pending,background,timer);
}
// Every completion is bound to the view that started the save, never to the current tab.
bool Window::startSave(DocView *v,const bp::Document &pending,bool background,const QElapsedTimer &timer){
 QString validation;
 if(!bp::writablePath(pending.path,&validation)){QMessageBox::warning(this,trKey("save"),validation);return false;}
 foreach(DocView *other,views)if(other!=v&&
   (bp::samePath(pending.path,other->doc.path)||bp::samePath(pending.path,other->saveTarget))){
  QMessageBox::warning(this,trKey("save"),trKey("error_file_already_open"));return false;
 }
 v->saveTarget=pending.path;
 const quint64 generation=v->editGeneration;
 QPointer<DocView> guard(v);
 auto complete=[this,guard,pending,generation,timer](bool ok,const QString &error,const QString &fingerprint){
  lastSaveOk=ok;
  if(!guard){lastSaveTotalMs=timer.nsecsElapsed()/1e6;return;}
  DocView *v=guard;v->saveTarget.clear();
  if(!ok){lastSaveTotalMs=timer.nsecsElapsed()/1e6;QMessageBox::critical(this,trKey("save"),error);return;}
  v->doc=pending;v->doc.text.clear();
  if(v->editGeneration==generation){
   v->edit->document()->setModified(false);
   clearRecovery();
  }
  watchDocument(v);v->diskHash=fingerprint;v->seenDiskHash=fingerprint;selectLanguage(v);remember(v->doc.path);foreach(BunnyPadPlugin *p,plugins)p->saved(v->doc.path);
  updateTab(v);if(v==cur)updateStatus();lastSaveTotalMs=timer.nsecsElapsed()/1e6;
 };
 if(!background){
  QString error,fingerprint;bool ok=bp::save(pending,&error,&fingerprint);complete(ok,error,fingerprint);
  lastSaveUiMs=timer.nsecsElapsed()/1e6;return ok;
 }
 SaveWorker *worker=new SaveWorker(pending);v->saveWorker=worker;
 updateBusy();
 connect(worker,&QThread::finished,this,[this,guard,worker,complete](){
  QElapsedTimer callback;callback.start();
  // Keep the guard held through plugin hooks and error dialogs.
  complete(worker->ok,worker->error,worker->fingerprint);if(guard)guard->saveWorker=0;
  updateBusy();worker->deleteLater();
  lastSaveUiMs+=callback.nsecsElapsed()/1e6;
 });
 worker->start();lastSaveUiMs=timer.nsecsElapsed()/1e6;return true;
}
void Window::loadInto(DocView *v,const bp::Document &d){
 v->doc=d;v->doc.text.clear();v->edit->setPlainText(d.text);v->edit->document()->setModified(false);remember(v->doc.path);
 foreach(BunnyPadPlugin *plug,plugins)plug->opened(v->doc.path);
 v->languagePath.clear();selectLanguage(v);watchDocument(v);v->diskHash=d.diskFingerprint;v->seenDiskHash=d.diskFingerprint;updateTab(v);clearRecovery();if(v==cur)updateStatus();
}
bool Window::open(const QString &p){
 if(cur->saveWorker){statusBar()->showMessage(trKey("save_in_progress"));return false;}
 // Initial opens may follow aliases, but the stored/watch/save path is canonical.
 // Reloads use bp::read directly and never follow a replaced symbolic link.
 QString input=bp::pathIdentity(p);
 if(tabsOn){foreach(DocView *x,orderedViews())if(bp::samePath(input,x->doc.path)||bp::samePath(input,x->saveTarget)){setCurrent(x);return true;}}
 bp::Document d;QString error;if(!bp::read(input,d,&error)){QMessageBox::warning(this,trKey("open"),error);return false;}
 if(tabsOn){
  foreach(DocView *x,orderedViews())if(bp::samePath(d.path,x->doc.path)){setCurrent(x);return true;}
  DocView *target=cur;
  if(!(cur->doc.path.isEmpty()&&!cur->edit->document()->isModified()&&cur->edit->document()->isEmpty())){target=newTab();if(!target)return false;}
  loadInto(target,d);return true;
 }
 if(!maybeSave())return false;
 loadInto(cur,d);return true;
}
void Window::openArgument(const QString &p){open(p);}
void Window::newDocument(){
 if(tabsOn){newTab();return;}
 if(!maybeSave())return;
 cur->doc=bp::Document();watchDocument();cur->languagePath.clear();selectLanguage();edit->clear();edit->document()->setModified(false);updateTab(cur);clearRecovery();updateStatus();
}
void Window::updateStatus(){
 if(!cur)return;
 setWindowTitle((cur->doc.path.isEmpty()?trKey("untitled"):QFileInfo(cur->doc.path).fileName())+(edit->document()->isModified()?" *":"")+" | "+trKey("app_name"));
 QTextCursor c=edit->textCursor();QString end=cur->doc.ending=="\r\n"?"CRLF":cur->doc.ending=="\r"?"CR":"LF";
 statusBar()->showMessage(trKey("status_position").arg(c.blockNumber()+1).arg(c.positionInBlock()+1).arg(cur->doc.encoding.toUpper(),end)+(edit->textCursor().hasSelection()?QString(" | %1 %2").arg(trKey("selected")).arg(qAbs(c.position()-c.anchor())):QString())+(cur->highlightLimited?(" | "+trKey("syntax_limited")):QString()));
}
// One session file holds every dirty tab plus clean named tabs, in tab order.
void Window::writeSession(){
 if(recoveryPath.isEmpty())return;
 QList<bp::SessionEntry> entries;int active=0;
 foreach(DocView *x,orderedViews()){
  bool dirty=x->edit->document()->isModified();
  if(!dirty&&x->doc.path.isEmpty())continue;
  bp::SessionEntry e;e.dirty=dirty;e.document=x->doc;e.document.text=dirty?x->edit->toPlainText():QString();
  if(x==cur)active=entries.size();
  entries.append(e);
 }
 if(entries.isEmpty())return;
 QString error;
 if(!bp::saveSessions(recoveryPath,entries,active,&error)&&!recoveryWarned){recoveryWarned=true;QMessageBox::warning(this,trKey("recovery"),error);}
}
void Window::snapshot(){
 if(recoveryPath.isEmpty())return;
 bool any=false;foreach(DocView *x,views)if(x->edit->document()->isModified())any=true;
 if(any)writeSession();
}
void Window::clearRecovery(){
 if(recoveryPath.isEmpty())return;
 bool any=false;foreach(DocView *x,views)if(x->edit->document()->isModified())any=true;
 if(any)writeSession();else QFile::remove(recoveryPath);
}
void Window::recover(){
 if(!QFile::exists(recoveryPath))return;
 QList<bp::SessionEntry> entries;int active=0;QString error;
 if(!bp::loadSessions(recoveryPath,entries,active,&error)){QMessageBox::warning(this,trKey("recovery"),error);return;}
 if(QMessageBox::question(this,trKey("recovery"),trKey("restore"),QMessageBox::Yes|QMessageBox::No,QMessageBox::Yes)!=QMessageBox::Yes){QFile::remove(recoveryPath);return;}
 if(entries.size()>1&&!tabsOn){applyTabs(true);statusBar()->showMessage(trKey("tabs_session"));}
 QList<DocView*> made,byEntry;
 foreach(const bp::SessionEntry &e,entries){
  bp::Document d=e.document;
  if(!d.path.isEmpty()&&!QFileInfo(d.path).isAbsolute()){
   if(!e.dirty){byEntry.append(0);continue;}d.path.clear();
  }
  DocView *duplicate=0;
  foreach(DocView *existing,made)if(bp::samePath(existing->doc.path,d.path))duplicate=existing;
  if(duplicate){
   if(!e.dirty){byEntry.append(duplicate);continue;}
   // Preserve every dirty buffer, but require Save As for conflicting names.
   d.path.clear();
  }
  if(!e.dirty){bp::Document fresh;QString readError;if(!bp::read(d.path,fresh,&readError)){byEntry.append(0);continue;}d=fresh;}
  DocView *v=made.isEmpty()?cur:addView();
  v->doc=d;v->doc.text.clear();v->edit->setPlainText(d.text);v->edit->document()->setModified(e.dirty);
  v->languagePath.clear();selectLanguage(v);watchDocument(v);
  // A crash file cannot prove which disk revision preceded unsaved edits.
  if(e.dirty&&!d.path.isEmpty())v->diskHash="recovery-unknown";
  else if(!e.dirty){v->diskHash=d.diskFingerprint;v->seenDiskHash=d.diskFingerprint;}
  updateTab(v);
  made.append(v);byEntry.append(v);
 }
 if(made.isEmpty()){QFile::remove(recoveryPath);return;}
 DocView *target=active>=0&&active<byEntry.size()&&byEntry[active]?byEntry[active]:made.first();
 setCurrent(target);updateStatus();
}
void Window::closeEvent(QCloseEvent *e){
 QString egg=bp::exitEggKey(QDate::currentDate());if(!egg.isEmpty()&&QMessageBox::question(this,trKey("app_name"),trKey(egg),QMessageBox::Ok|QMessageBox::Cancel,QMessageBox::Cancel)!=QMessageBox::Ok){e->ignore();return;}
 foreach(DocView *x,views)if(x->saveWorker){statusBar()->showMessage(trKey("save_in_progress"));e->ignore();return;}
 QList<DocView*> dirty;foreach(DocView *x,orderedViews())if(x->edit->document()->isModified())dirty.append(x);
 if(dirty.size()==1){setCurrent(dirty.first());if(!maybeSave()){e->ignore();return;}}
 else if(dirty.size()>1){
  QStringList names;foreach(DocView *x,dirty)names.append(x->doc.path.isEmpty()?trKey("untitled"):QFileInfo(x->doc.path).fileName());
  QMessageBox box(QMessageBox::Question,trKey("app_name"),trKey("unsaved_tabs")+"\n\n"+names.join("\n"),QMessageBox::SaveAll|QMessageBox::Discard|QMessageBox::Cancel,this);
  box.setDefaultButton(QMessageBox::Cancel);
  int answer=box.exec();
  if(answer==QMessageBox::SaveAll){
   foreach(DocView *x,dirty){setCurrent(x);if(!save()||x->edit->document()->isModified()){clearRecovery();e->ignore();return;}}
  }else if(answer!=QMessageBox::Discard){e->ignore();return;}
 }
 recoveryTimer.stop();prefs.setValue("geometry",saveGeometry());prefs.setValue("font",edit->font().toString());prefs.sync();
 if(!recoveryPath.isEmpty())QFile::remove(recoveryPath);
 e->accept();
}
static QString assetsDir(){return appDataDir()+"/assets";}
static QString themesDir(){return assetsDir()+"/qss";}
static QString activeQss(){return themesDir()+"/stylesheet.qss";}
static QString installAsset(const QString &relative){
 QString external=QCoreApplication::applicationDirPath()+"/assets/"+relative;
 if(QFileInfo(external).isFile())return external;
 return ":/"+relative;
}
static void ensureUserAssets(){
 // Restore each missing file independently. Never overwrite any existing user asset.
 const char *dirs[]={"icons","branding","qss"};
 for(int i=0;i<3;++i){QString sub=QString::fromLatin1(dirs[i]);QDir resources(":/"+sub);QDir external(QCoreApplication::applicationDirPath()+"/assets/"+sub);
  QStringList names=resources.entryList(QDir::Files);names+=external.entryList(QDir::Files);names.removeDuplicates();
  QDir().mkpath(assetsDir()+"/"+sub);
  foreach(QString name,names){QString target=assetsDir()+"/"+sub+"/"+name;if(QFileInfo(target).exists()||QFileInfo(target).isSymLink())continue;
   QByteArray bytes;QString error;if(bp::readAsset(installAsset(sub+"/"+name),1024*1024,bytes,&error))bp::atomicWrite(target,bytes,&error);
  }
 }
}
static QStringList colorRoles(){return QStringList()<<"window"<<"text"<<"editor_bg"<<"editor_fg"<<"selection"<<"gutter"<<"accent";}
static bool readQss(const QString &path,QString &qss,QString *error){
 QByteArray bytes;if(!bp::readAsset(path,262144,bytes,error))return false;
 QTextCodec::ConverterState state;qss=QTextCodec::codecForName("UTF-8")->toUnicode(bytes.constData(),bytes.size(),&state);
 if(state.invalidChars||state.remainingChars){if(error)*error=S("error_theme_not_utf8");return false;}
 if(qss.trimmed().isEmpty()){if(error)*error=S("error_theme_empty");return false;}return bp::validateQss(qss,error);
}
static bool qssParseFailed=false;
static QtMessageHandler priorThemeHandler=0;
static void themeMessage(QtMsgType type,const QMessageLogContext &context,const QString &text){
 if(text.contains("Could not parse")||text.contains("Unknown property"))qssParseFailed=true;
 if(priorThemeHandler)priorThemeHandler(type,context,text);
}
bool Window::applyQss(const QString &qss,QString *error){
 if(!bp::validateQss(qss,error))return false;
 QString previous=qApp->styleSheet();qssParseFailed=false;priorThemeHandler=qInstallMessageHandler(themeMessage);
 qApp->setStyleSheet(qss);foreach(QWidget *widget,qApp->allWidgets())widget->ensurePolished();
 qInstallMessageHandler(priorThemeHandler);priorThemeHandler=0;
 if(qssParseFailed){qApp->setStyleSheet(previous);if(error)*error=S("error_theme_unparsable");return false;}
 currentQss=qss;foreach(DocView *x,views)x->highlighter->refreshColors();return true;
}
// Native look: Windows uses its own style (windows11 on new Qt6, windowsvista on Qt5, which also covers XP);
// other platforms keep whatever style and palette the platform theme gave us at startup.
static QString g_initialStyle;
static QString nativeStyleName(){
#ifdef Q_OS_WIN
 QStringList want;
#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
 want<<"windows11"<<"windowsvista"<<"Windows";
#else
 want<<"windowsvista"<<"windowsxp"<<"Windows";
#endif
 const QStringList keys=QStyleFactory::keys();
 foreach(QString n,want)foreach(QString k,keys)if(k.compare(n,Qt::CaseInsensitive)==0)return k;
#endif
 return g_initialStyle;
}
bool Window::resetTheme(QString *error){
 // Delete the user stylesheet so the pristine install copy is regenerated, and leave native mode.
 QFile::remove(activeQss());
 prefs.setValue("system_theme",false);prefs.sync();
 applyTheme();
 QFileInfo regenerated(activeQss());
 if(!regenerated.isFile()){if(error)*error=trKey("error_theme_restore_failed");return false;}
 return true;
}
void Window::applyNative(bool on){
 if(g_initialStyle.isEmpty())g_initialStyle=qApp->style()->objectName();
 if(on){
  qApp->setStyleSheet(QString());
  QString n=nativeStyleName();
  if(!n.isEmpty()&&qApp->style()->objectName().compare(n,Qt::CaseInsensitive)!=0){QStyle *st=QStyleFactory::create(n);if(st)qApp->setStyle(st);}
  currentQss.clear();
 }else{
  QString n=g_initialStyle;
  if(!n.isEmpty()&&qApp->style()->objectName().compare(n,Qt::CaseInsensitive)!=0){QStyle *st=QStyleFactory::create(n);if(st)qApp->setStyle(st);}
 }
 foreach(QWidget *widget,qApp->allWidgets())widget->update();
 foreach(DocView *x,views){x->highlighter->refreshColors();}
}
void Window::applyTheme(){
 if(g_initialStyle.isEmpty())g_initialStyle=qApp->style()->objectName();
 static bool hooked=false;
#if QT_VERSION >= QT_VERSION_CHECK(6, 5, 0)
 if(!hooked){hooked=true;connect(QGuiApplication::styleHints(),&QStyleHints::colorSchemeChanged,this,[this](Qt::ColorScheme){if(prefs.value("system_theme",false).toBool())applyNative(true);});}
#else
 hooked=true;
#endif
 if(prefs.value("system_theme",false).toBool()){applyNative(true);return;}
 applyNative(false);
 ensureUserAssets();QString qss,error;
 if(!readQss(activeQss(),qss,&error)||!applyQss(qss,&error)){
  qWarning("Invalid user stylesheet; using pristine install default: %s",qPrintable(error));
  if(!readQss(installAsset("qss/stylesheet.qss"),qss,&error)||!applyQss(qss,&error)){
   // An invalid external installation must not break the packaged emergency default.
   if(!readQss(":/qss/stylesheet.qss",qss,&error)||!applyQss(qss,&error))applyQss(QString());
  }
 }
}
struct ThemeGradient{bool on;QColor mid,end;int angle;QSet<QString> touched;ThemeGradient():on(false),angle(45){}};
static QString gradientFill(const QMap<QString,QColor> &c,const ThemeGradient &g){
 if(!g.on)return c["window"].name();
 double a=g.angle*3.14159265358979/180.0,dx=qCos(a),dy=qSin(a);
 QString f="qlineargradient(x1:"+QString::number(0.5-0.5*dx,'f',3)+",y1:"+QString::number(0.5-0.5*dy,'f',3)+",x2:"+QString::number(0.5+0.5*dx,'f',3)+",y2:"+QString::number(0.5+0.5*dy,'f',3)+",stop:0 "+c["window"].name();
 if(g.mid.isValid())f+=",stop:0.5 "+g.mid.name();
 return f+",stop:1 "+g.end.name()+")";
}
// Read the first gradient from a stylesheet (our default theme is a diagonal gradient).
static bool parseGradient(const QString &qss,QMap<QString,QColor> &c,ThemeGradient &g){
 QString plain=qss;plain.remove(QRegularExpression("/\\*.*?\\*/",QRegularExpression::DotMatchesEverythingOption));
 QRegularExpression head("qlineargradient\\(([^)]*)\\)");QRegularExpressionMatch m=head.match(plain);if(!m.hasMatch())return false;
 QString body=m.captured(1);QRegularExpression num("([xy][12])\\s*:\\s*(-?[0-9.]+)");QMap<QString,double> v;
 QRegularExpressionMatchIterator it=num.globalMatch(body);while(it.hasNext()){QRegularExpressionMatch n=it.next();v[n.captured(1)]=n.captured(2).toDouble();}
 QRegularExpression stop("stop\\s*:\\s*([0-9.]+)\\s+(#[0-9A-Fa-f]{6})");QList<QColor> cols;
 it=stop.globalMatch(body);while(it.hasNext()){QRegularExpressionMatch n=it.next();cols<<QColor(n.captured(2));}
 if(cols.size()<2||cols.size()>3)return false;
 c["window"]=cols.first();g.end=cols.last();g.mid=cols.size()==3?cols[1]:QColor();
 double dx=v.value("x2",1)-v.value("x1",0),dy=v.value("y2",1)-v.value("y1",0);
 g.angle=int(qRound(qAtan2(dy,dx)*180.0/3.14159265358979));if(g.angle<0)g.angle+=360;g.on=true;return true;
}
static int luminance(const QColor &q){return q.red()*299+q.green()*587+q.blue()*114;}
// Keep the editor text colour when it contrasts with the selection; otherwise use black or white.
static QString selectionText(const QMap<QString,QColor> &c){
 int sel=luminance(c["selection"]),fg=luminance(c["editor_fg"]);
 if(qAbs(sel-fg)>=100000)return c["editor_fg"].name();
 return sel>150000?"#000000":"#ffffff";
}
static QString customQss(QString base,const QMap<QString,QColor> &c,const QFont &font,const ThemeGradient &grad=ThemeGradient()){
 int start=base.indexOf("/* BUNNYPAD CUSTOM BEGIN */"),end=base.indexOf("/* BUNNYPAD CUSTOM END */");
 if(start>=0&&end>start)base.remove(start,end-start+QString("/* BUNNYPAD CUSTOM END */").size());
 QString family=font.family();family.replace('\\',"\\\\");family.replace('"',"\\\"");family.remove('\n');family.remove('\r');
 QString rules="\n/* BUNNYPAD CUSTOM BEGIN */\n";
 // Only emit rules for what the user actually changed, so an untouched theme (gradients included) stays as shipped.
 QString fill=gradientFill(c,grad);const QSet<QString> &t=grad.touched;
 bool win=t.contains("window")||t.contains("gradient"),txt=t.contains("text");
 if(win||txt){
  QString tc=txt?" color: "+c["text"].name()+";":QString();
  if(grad.on&&win){
   rules+="QMainWindow, QDialog, QToolBar, QMenu { background: "+fill+";"+tc+" }\n";
   rules+="QMainWindow *, QDialog *, QMenuBar, QStatusBar { background: transparent;"+tc+" }\n";
  }else if(win)rules+="QMainWindow, QDialog, QMainWindow *, QDialog *, QToolBar, QMenu, QMenuBar, QStatusBar { background-color: "+c["window"].name()+";"+tc+" }\n";
  else rules+="QMainWindow *, QDialog *, QToolBar, QMenu, QMenuBar, QStatusBar { "+tc+" }\n";
 }
 if(win)rules+="QComboBox QAbstractItemView, QToolTip { background: "+fill+";"+(txt?" color: "+c["text"].name()+";":QString())+" }\n";
 QString ed;
 if(t.contains("editor_bg"))ed+="background: "+c["editor_bg"].name()+"; ";
 if(t.contains("editor_fg"))ed+="color: "+c["editor_fg"].name()+"; ";
 if(t.contains("gutter"))ed+="alternate-background-color: "+c["gutter"].name()+"; ";
 if(t.contains("selection")||t.contains("editor_fg"))ed+="selection-background-color: "+c["selection"].name()+"; selection-color: "+selectionText(c)+"; ";
 if(t.contains("font"))ed+="font-family: \""+family+"\"; font-size: "+QString::number(qMax(1,font.pointSize()))+"pt; font-weight: "+(font.bold()?QString("bold"):QString("normal"))+"; font-style: "+(font.italic()?QString("italic"):QString("normal"))+"; ";
 if(!ed.isEmpty())rules+="QPlainTextEdit, QMainWindow QPlainTextEdit, QDialog QPlainTextEdit { "+ed+"}\n";
 if(t.contains("accent"))rules+="QPushButton:hover, QLineEdit:focus { border: 1px solid "+c["accent"].name()+"; }\n";
 rules+="/* BUNNYPAD CUSTOM END */\n";return base+rules;
}
void Window::customizeTheme(){
 QDialog d(this);d.setWindowTitle(trKey("customize_theme"));QFormLayout layout(&d);
 QString base=currentQss,original=currentQss;QFont font=edit->font(),oldFont=edit->font();
 QMap<QString,QColor> colors;QPalette p=edit->palette();colors["window"]=palette().color(QPalette::Window);colors["text"]=palette().color(QPalette::WindowText);colors["editor_bg"]=p.color(QPalette::Base);colors["editor_fg"]=p.color(QPalette::Text);colors["selection"]=p.color(QPalette::Highlight);colors["gutter"]=p.color(QPalette::AlternateBase);colors["accent"]=p.color(QPalette::Link);
ThemeGradient grad;parseGradient(currentQss,colors,grad);
 QCheckBox sysBox(trKey("follow_system_theme"));sysBox.setChecked(prefs.value("system_theme",false).toBool());layout.addRow(&sysBox);
 QLineEdit name(trKey("default_custom_theme_name"));layout.addRow(trKey("theme_name"),&name);
 QMap<QString,QPushButton*> colorButtons;
 auto preview=[&](){if(sysBox.isChecked())return;QString error;if(!applyQss(customQss(base,colors,font,grad),&error))QMessageBox::warning(&d,trKey("theme"),error);};
 foreach(QString k,colorRoles()){
  QPushButton *b=new QPushButton(colors[k].name());colorButtons[k]=b;layout.addRow(trKey("color_"+k),b);
  connect(b,&QPushButton::clicked,&d,[&,k,b](){QColor c=QColorDialog::getColor(colors[k],&d,trKey("color_"+k));if(c.isValid()){colors[k]=c;grad.touched.insert(k);b->setText(c.name());preview();}});
 }
QCheckBox gradBox(trKey("gradient_background"));gradBox.setChecked(grad.on);layout.addRow(&gradBox);
 QPushButton midButton,endButton;QSpinBox angleBox;angleBox.setRange(0,359);angleBox.setSuffix(QString::fromUtf8("\u00b0"));angleBox.setValue(grad.angle);
 midButton.setText(grad.mid.isValid()?grad.mid.name():trKey("gradient_mid_none"));endButton.setText(grad.end.isValid()?grad.end.name():QColor("#000000").name());if(!grad.end.isValid())grad.end=QColor("#000000");
 layout.addRow(trKey("gradient_mid"),&midButton);layout.addRow(trKey("gradient_end"),&endButton);layout.addRow(trKey("gradient_angle"),&angleBox);
 connect(&sysBox,&QCheckBox::toggled,&d,[&](bool on){if(on)applyNative(true);else{applyNative(false);QString e;applyQss(customQss(base,colors,font,grad),&e);}});
 connect(&gradBox,&QCheckBox::toggled,&d,[&](bool on){grad.on=on;grad.touched.insert("gradient");preview();});
 connect(&endButton,&QPushButton::clicked,&d,[&](){QColor q=QColorDialog::getColor(grad.end,&d,trKey("gradient_end"));if(q.isValid()){grad.end=q;grad.touched.insert("gradient");endButton.setText(q.name());preview();}});
 connect(&midButton,&QPushButton::clicked,&d,[&](){QColor q=QColorDialog::getColor(grad.mid.isValid()?grad.mid:grad.end,&d,trKey("gradient_mid"));if(q.isValid()){grad.mid=q;grad.touched.insert("gradient");midButton.setText(q.name());preview();}});
 connect(&angleBox,static_cast<void(QSpinBox::*)(int)>(&QSpinBox::valueChanged),&d,[&](int v){grad.angle=v;grad.touched.insert("gradient");preview();});
 QPushButton fontButton(trKey("font"));layout.addRow(&fontButton);connect(&fontButton,&QPushButton::clicked,&d,[&](){bool ok;QFont f=QFontDialog::getFont(&ok,font,&d);if(ok){font=f;grad.touched.insert("font");preview();}});
 QPushButton importButton(trKey("import_theme")),exportButton(trKey("export_theme"));layout.addRow(&importButton,&exportButton);
 connect(&importButton,&QPushButton::clicked,&d,[&](){QString path=QFileDialog::getOpenFileName(&d,trKey("import_theme"),QString(),trKey("filter_qss_files"));if(path.isEmpty())return;QString qss,error;if(!readQss(path,qss,&error)||!applyQss(qss,&error)){QMessageBox::warning(&d,trKey("theme"),error);return;}base=qss;font=edit->font();QPalette p=edit->palette();colors["window"]=palette().color(QPalette::Window);colors["text"]=palette().color(QPalette::WindowText);colors["editor_bg"]=p.color(QPalette::Base);colors["editor_fg"]=p.color(QPalette::Text);colors["selection"]=p.color(QPalette::Highlight);colors["gutter"]=p.color(QPalette::AlternateBase);colors["accent"]=p.color(QPalette::Link);grad=ThemeGradient();parseGradient(currentQss,colors,grad);if(!grad.end.isValid())grad.end=QColor("#000000");gradBox.setChecked(grad.on);angleBox.setValue(grad.angle);endButton.setText(grad.end.name());midButton.setText(grad.mid.isValid()?grad.mid.name():trKey("gradient_mid_none"));foreach(QString k,colorRoles())colorButtons[k]->setText(colors[k].name());name.setText(QFileInfo(path).completeBaseName());});
 connect(&exportButton,&QPushButton::clicked,&d,[&](){QString path=QFileDialog::getSaveFileName(&d,trKey("export_theme"),QString(),trKey("filter_qss_files"));if(path.isEmpty())return;
  // Export copies never overwrite a shipped or installed file, even if selected manually.
  QString target=QFileInfo(path).absoluteFilePath(),install=QFileInfo(QCoreApplication::applicationDirPath()).canonicalFilePath()+"/";QString canonical=QFileInfo(path).canonicalFilePath();
  if(target.startsWith(install)||(!canonical.isEmpty()&&canonical.startsWith(install))){QMessageBox::warning(&d,trKey("theme"),trKey("theme_readonly"));return;}
  if(!path.endsWith(".qss",Qt::CaseInsensitive))path+=".qss";
  QString error;if(!bp::atomicWrite(path,customQss(base,colors,font,grad).toUtf8(),&error))QMessageBox::warning(&d,trKey("theme"),error);
 });
 QPushButton saveCopy(trKey("save_theme_copy"));layout.addRow(&saveCopy);connect(&saveCopy,&QPushButton::clicked,&d,[&](){QString id="theme_"+name.text();id.replace(QRegularExpression("[^A-Za-z0-9_]"),"_");id=id.left(60)+"_"+QUuid::createUuid().toString().remove('{').remove('}').remove('-');QString error;if(!bp::atomicWrite(themesDir()+"/"+id+".qss",customQss(base,colors,font,grad).toUtf8(),&error))QMessageBox::warning(&d,trKey("theme"),error);});
 QPushButton resetButton(trKey("reset_theme"));layout.addRow(&resetButton);
 bool resetDone=false;
 connect(&resetButton,&QPushButton::clicked,&d,[&](){QString qss,error;if(!resetTheme(&error)){QMessageBox::warning(&d,trKey("theme"),error);return;}
  resetDone=true;qss=currentQss;sysBox.blockSignals(true);sysBox.setChecked(false);sysBox.blockSignals(false);
  base=qss;font=edit->font();QPalette q=edit->palette();colors["window"]=palette().color(QPalette::Window);colors["text"]=palette().color(QPalette::WindowText);colors["editor_bg"]=q.color(QPalette::Base);colors["editor_fg"]=q.color(QPalette::Text);colors["selection"]=q.color(QPalette::Highlight);colors["gutter"]=q.color(QPalette::AlternateBase);colors["accent"]=q.color(QPalette::Link);
  grad=ThemeGradient();parseGradient(currentQss,colors,grad);if(!grad.end.isValid())grad.end=QColor("#000000");gradBox.setChecked(grad.on);angleBox.setValue(grad.angle);endButton.setText(grad.end.name());midButton.setText(grad.mid.isValid()?grad.mid.name():trKey("gradient_mid_none"));foreach(QString k,colorRoles())colorButtons[k]->setText(colors[k].name());
  });
 QLabel info(trKey("theme_preview"));info.setWordWrap(true);info.setMinimumHeight(64);d.setMinimumWidth(480);layout.addRow(&info);
 QDialogButtonBox buttons(QDialogButtonBox::Save|QDialogButtonBox::Cancel);layout.addRow(&buttons);
 connect(&buttons,&QDialogButtonBox::rejected,&d,&QDialog::reject);
 connect(&buttons,&QDialogButtonBox::accepted,&d,[&](){
  if(sysBox.isChecked()){prefs.setValue("system_theme",true);applyNative(true);d.accept();return;}
  prefs.setValue("system_theme",false);
  QString error,qss=customQss(base,colors,font,grad);if(!applyQss(qss,&error)||!bp::atomicWrite(activeQss(),qss.toUtf8(),&error)){QMessageBox::warning(&d,trKey("theme"),error);return;}
  d.accept();
 });
 if(d.exec()!=QDialog::Accepted&&!resetDone){edit->setFont(oldFont);if(prefs.value("system_theme",false).toBool())applyNative(true);else{applyNative(false);applyQss(original);}}
}
void Window::preferences(){
 QDialog d(this);d.setWindowTitle(trKey("preferences"));QFormLayout l(&d);
 QString previousQss=currentQss;QByteArray previousBytes;bp::readAsset(activeQss(),262144,previousBytes);
 QComboBox theme;theme.addItem(trKey("current_theme"),"");theme.addItem(trKey("theme_system"),"system.qss");theme.addItem(trKey("theme_light"),"light.qss");theme.addItem(trKey("theme_dark"),"dark.qss");theme.addItem(trKey("default_theme"),"stylesheet.qss");theme.addItem(trKey("old_default_theme"),"old-default-stylesheet.qss");
 QDir td(themesDir());foreach(QString f,td.entryList(QStringList()<<"theme_*.qss",QDir::Files|QDir::NoSymLinks))theme.addItem(QFileInfo(f).completeBaseName(),f);
 l.addRow(trKey("theme"),&theme);
 connect(&theme,static_cast<void(QComboBox::*)(int)>(&QComboBox::currentIndexChanged),&d,[this,&theme,&d](int i){
  QString file=theme.itemData(i).toString();if(file.isEmpty())return;QString qss,error;QString path=file.startsWith("theme_")?themesDir()+"/"+file:installAsset("qss/"+file);
  if(!readQss(path,qss,&error)||!applyQss(qss,&error)||!bp::atomicWrite(activeQss(),qss.toUtf8(),&error))QMessageBox::warning(&d,trKey("theme"),error);
 });
 QPushButton reset(trKey("reset_theme"));l.addRow(&reset);connect(&reset,&QPushButton::clicked,&d,[this,&d](){QString error;if(!resetTheme(&error))QMessageBox::warning(&d,trKey("theme"),error);});
 QComboBox lang;lang.addItems(QStringList()<<"system"<<"en"<<"de"<<"es");lang.setCurrentText(prefs.value("locale","system").toString());l.addRow(trKey("language"),&lang);
 QSpinBox seconds;seconds.setRange(5,300);seconds.setValue(prefs.value("recovery_seconds",15).toInt());l.addRow(trKey("recovery_seconds"),&seconds);
 QCheckBox tabsBox(trKey("tabs_preference"));tabsBox.setChecked(prefs.value("tabs_enabled",false).toBool());l.addRow(&tabsBox);
 QLabel note(trKey("language_restart"));note.setWordWrap(true);l.addRow(&note);
 QDialogButtonBox buttons(QDialogButtonBox::Ok|QDialogButtonBox::Cancel);l.addRow(&buttons);
 connect(&buttons,&QDialogButtonBox::accepted,&d,&QDialog::accept);connect(&buttons,&QDialogButtonBox::rejected,&d,&QDialog::reject);
 if(d.exec()==QDialog::Accepted){prefs.setValue("locale",lang.currentText());prefs.setValue("recovery_seconds",seconds.value());recoveryTimer.setInterval(seconds.value()*1000);applyTheme();if(setTabsPreference(tabsBox.isChecked()))QMessageBox::information(this,trKey("preferences"),trKey("tabs_restart"));}else{QString error;if(!previousBytes.isEmpty())bp::atomicWrite(activeQss(),previousBytes,&error);applyQss(previousQss);}
}
// User regexes need the same engine limits as plugin highlighting. Restrict
// their subject too: a match limit alone is not a wall-clock limit across starts.
static bool findPattern(const QString &query,bool regex,bool sensitive,int characters,
                        QRegularExpression &re,QString &error){
 if(query.size()>4096){error=S("error_search_too_long");return false;}
 QString pattern=QRegularExpression::escape(query);
 if(regex){
  if(query.size()>512||query.contains("(*")){
   error=S("error_regex_too_complex");return false;
  }
  if(characters>65537){error=S("error_regex_document_too_large");return false;}
  pattern="(*LIMIT_MATCH=1000)(*LIMIT_RECURSION=64)"+query;
 }
 re=QRegularExpression(pattern);
 if(!sensitive)re.setPatternOptions(QRegularExpression::CaseInsensitiveOption);
 if(!re.isValid()){error=re.errorString();return false;}
 return true;
}
void Window::showFind(){findBar->show();query->setFocus();query->selectAll();}
bool Window::find(bool backwards){
 if(query->text().isEmpty()){findState->clear();return false;}
 QRegularExpression re;QString error;
 if(!findPattern(query->text(),regex->isChecked(),caseSensitive->isChecked(),
                 edit->document()->characterCount(),re,error)){findState->setText(error);return false;}
 QTextDocument::FindFlags flags;if(caseSensitive->isChecked())flags|=QTextDocument::FindCaseSensitively;if(backwards)flags|=QTextDocument::FindBackward;
 QTextCursor from=edit->textCursor();QTextCursor c=edit->document()->find(re,from,flags);
 if(c.isNull()){from.movePosition(backwards?QTextCursor::End:QTextCursor::Start);c=edit->document()->find(re,from,flags);}
 if(c.isNull()){findState->setText(trKey("not_found"));return false;}
 edit->setTextCursor(c);edit->ensureCursorVisible();findState->clear();return true;
}
void Window::replaceOne(){
 // Replace the current match, not the next one; unrelated selections are never replaced.
 if(query->text().isEmpty())return;
 QRegularExpression re;QString error;
 if(!findPattern(query->text(),regex->isChecked(),caseSensitive->isChecked(),
                 edit->document()->characterCount(),re,error)){findState->setText(error);return;}
 QTextCursor c=edit->textCursor();QString selected=c.selectedText();selected.replace(QChar(0x2029),'\n');
 QRegularExpressionMatch m=re.match(selected);
 bool matches=c.hasSelection()&&m.hasMatch()&&m.capturedStart()==0&&m.capturedLength()==selected.size();
 if(!matches){if(!find())return;c=edit->textCursor();}
 c.insertText(replacement->text());edit->setTextCursor(c);
}
void Window::replaceAll(){
 if(query->text().isEmpty())return;
 QRegularExpression re;QString error;
 if(!findPattern(query->text(),regex->isChecked(),caseSensitive->isChecked(),
                 edit->document()->characterCount(),re,error)){findState->setText(error);return;}
 // Match original text once, apply edits backwards. Zero-width and self-containing replacements terminate.
 QString text=edit->toPlainText();QList<QPair<int,int> > matches;
 QElapsedTimer budget;budget.start();qint64 resultSize=text.size();
 QRegularExpressionMatchIterator it=re.globalMatch(text);
 while(it.hasNext()){
  QRegularExpressionMatch m=it.next();
  resultSize+=qint64(replacement->text().size())-m.capturedLength();
  if(matches.size()>=10000||resultSize>bp::MaxBytes||budget.elapsed()>250){
   findState->setText(trKey("error_replace_all_budget"));return;
  }
  matches.append(qMakePair(int(m.capturedStart()),int(m.capturedLength())));
 }
 if(!it.isValid()){findState->setText(trKey("error_regex_failed"));return;}
 QTextCursor c(edit->document());c.beginEditBlock();
 for(int i=matches.size()-1;i>=0;--i){c.setPosition(matches[i].first);c.setPosition(matches[i].first+matches[i].second,QTextCursor::KeepAnchor);c.insertText(replacement->text());}
 c.endEditBlock();findState->setText(QString::number(matches.size()));
}
bool Window::exportPdf(const QString &path,QString *error){
 if(!bp::writablePath(path,error))return false;
 foreach(DocView *v,views)if(bp::samePath(path,v->doc.path)||bp::samePath(path,v->saveTarget)){
  if(error)*error=trKey("error_pdf_overwrite_open");
  return false;
 }
 QTemporaryFile temporary;
 if(!temporary.open()){if(error)*error=temporary.errorString();return false;}
 QString output=temporary.fileName();temporary.close();
 {
  QPrinter printer(QPrinter::HighResolution);printer.setOutputFormat(QPrinter::PdfFormat);printer.setOutputFileName(output);
  edit->document()->print(&printer);
  if(printer.printerState()==QPrinter::Error){if(error)*error=trKey("print_error");return false;}
 }
 QFile file(output);
 if(!file.open(QIODevice::ReadOnly)){if(error)*error=file.errorString();return false;}
 QByteArray bytes=file.read(128*1024*1024+1);
 if(bytes.size()>128*1024*1024||!bytes.startsWith("%PDF-")||file.error()!=QFile::NoError){if(error)*error=trKey("print_error");return false;}
 return bp::atomicWrite(path,bytes,error);
}
void Window::printDocument(bool pdf){
 if(pdf){
  QString path=QFileDialog::getSaveFileName(this,trKey("pdf"),QString(),trKey("filter_pdf"));if(path.isEmpty())return;
  QString error;if(!exportPdf(path,&error))QMessageBox::critical(this,trKey("print"),error);return;
 }
 QPrinter p(QPrinter::HighResolution);QPrintDialog d(&p,this);if(d.exec()!=QDialog::Accepted)return;
 edit->document()->print(&p);if(p.printerState()==QPrinter::Error)QMessageBox::critical(this,S("print"),S("print_error"));
}
static QString osDescription(){
#ifdef Q_OS_LINUX
 return S("os_description_linux").arg(QSysInfo::prettyProductName(),QSysInfo::kernelVersion());
#else
 return S("os_description_other").arg(QSysInfo::prettyProductName(),QSysInfo::kernelVersion());
#endif
}
void Window::dialog(const QString &title,const QString &text,const QString &icon,const std::function<void()> &click){
 QDialog d(this);d.setWindowTitle(title);QVBoxLayout l(&d);
 // A clickable QLabel keeps the full-colour logo; a disabled QPushButton icon was drawn grey.
 QPushButton logo;logo.setFlat(true);logo.setFocusPolicy(click?Qt::StrongFocus:Qt::NoFocus);
 QPixmap pix(":/"+(icon.isEmpty()?QString("branding/bunnypad"):icon)+".png");
 if(!pix.isNull()){QPixmap scaled=pix.scaled(QSize(160,160),Qt::KeepAspectRatio,Qt::SmoothTransformation);logo.setIcon(QIcon(scaled));logo.setIconSize(scaled.size());logo.setFixedSize(scaled.size()+QSize(12,12));}
 logo.setStyleSheet("QPushButton,QPushButton:hover,QPushButton:pressed{border:none;background:transparent;}");
 l.addWidget(&logo,0,Qt::AlignHCenter);
 if(click)connect(&logo,&QPushButton::clicked,&d,[click](){click();});
 QLabel chararom("<a href=\"https://chararom.xyz\">From the developer of CharaROM</a>");chararom.setOpenExternalLinks(true);chararom.setAlignment(Qt::AlignHCenter);{QPalette lp=chararom.palette();lp.setColor(QPalette::Link,QColor("#ffffff"));lp.setColor(QPalette::LinkVisited,QColor("#ffffff"));chararom.setPalette(lp);}if(title==trKey("about_bunnypad")||title==trKey("credits"))l.addWidget(&chararom);
 QLabel body(text);body.setTextFormat(Qt::PlainText);body.setWordWrap(true);body.setAlignment(Qt::AlignHCenter);body.setTextInteractionFlags(Qt::TextSelectableByMouse);l.addWidget(&body);
 QDialogButtonBox b(QDialogButtonBox::Ok);l.addWidget(&b);connect(&b,&QDialogButtonBox::accepted,&d,&QDialog::accept);d.setMinimumWidth(620);d.resize(620,260);d.exec();
}
void Window::sysinfo(){
 QString text=trKey("sysinfo_os").arg(osDescription())+"\n"+trKey("sysinfo_cpu_architecture").arg(QSysInfo::currentCpuArchitecture())+"\nQt "+qVersion()+"\n";
 QScreen *sc=QGuiApplication::primaryScreen();if(sc)text+=trKey("sysinfo_screen_resolution").arg(sc->geometry().width()).arg(sc->geometry().height())+"\n";
 QStorageInfo st=QStorageInfo::root();if(st.isValid())text+=trKey("sysinfo_disk").arg(st.bytesTotal()/(1024LL*1024*1024)).arg(st.bytesAvailable()/(1024LL*1024*1024))+"\n";
 text+=trKey("installation_directory")+QCoreApplication::applicationDirPath();
 dialog(trKey("system_information"),text,"icons/info");
}
void Window::about(){
 QStringList phrases;for(int i=0;i<22;++i)phrases<<trKey("about_phrase_"+QString::number(i));
 QString build=edition()+", "+QString(__DATE__);
 dialog(trKey("about_bunnypad"),QString::fromUtf8("BunnyPad\u2122\n\n")+trKey("description")+"\n\n"+trKey("about_copyright")+"\n"+trKey("about_license")+"\n\n"+
  phrases.at(int(QDateTime::currentMSecsSinceEpoch()%phrases.size()))+
  "\n\n"+trKey("about_developer_information")+"\n"+trKey("about_build").arg(build)+"\nInternal Name: Codename PBbunnypower Notepad Variant Bun Valley (FPL 1)\nEngine: PrettyFonts\n\n"+trKey("about_running_on_os").arg(osDescription())+
  "\n"+trKey("about_installed_at_path").arg(QCoreApplication::applicationDirPath()));
}
void Window::credits(){
 dialog(trKey("credits"),trKey("credits_text"),"branding/gsyt",[this](){
  dialog(trKey("app_name"),trKey("about_tagline"),"branding/bunnypad",[this](){dialog(trKey("snails"),QString(500,'@'));});
 });
}
void Window::cake(){
 dialog(trKey("cake_d"),trKey("cake_text"),"icons/nocake",[this](){dialog(trKey("momentum_and_portals"),trKey("momentum_text"));});
}
void Window::support(){
 QDialog d(this);d.setWindowTitle(trKey("support"));QVBoxLayout l(&d);
 const char *urls[]={"http://bunnypad.eclipse.cx/","https://t.me/bunnypaddev","https://chararom.xyz","https://throne.com/bunnypad"};
 for(int i=0;i<4;++i){QString u=QString::fromLatin1(urls[i]);QPushButton *b=new QPushButton(u);l.addWidget(b);connect(b,&QPushButton::clicked,&d,[u](){QDesktopServices::openUrl(QUrl(u));});}
 QDialogButtonBox b(QDialogButtonBox::Close);l.addWidget(&b);connect(&b,&QDialogButtonBox::rejected,&d,&QDialog::reject);d.exec();
}
void Window::downloads(){
 QDialog d(this);d.setWindowTitle(trKey("download_options"));QVBoxLayout l(&d);
 struct Item{const char *name,*url;};
 struct Group{const char *title;Item items[3];int n;};
 const Group groups[]={
  {"app_name",{{"link_latest_stable_release","https://garrystraityt.itch.io/bunnypad"},{"link_latest_stable_source","https://github.com/GSYT-Productions/BunnyPad-SRC/"},{"link_customizer","https://gsyt-productions.github.io/BunnyPadCustomizer/"}},3},
  {"link_group_tech_stuff",{{"link_tech_stuff_website","https://teknixstuff.com"},{"link_chararom_download","https://github.com/chararomandroid"},{"",""}},2},
  {"link_group_community",{{"link_discord","https://discord.gg/QKnmynMYjy"},{"link_donation","https://throne.com/bunnypad"},{"link_donate_tech_stuff","https://teknixstuff.com/Network/Donate/"}},3}};
 for(unsigned g=0;g<sizeof(groups)/sizeof(groups[0]);++g){
  QGroupBox *box=new QGroupBox(trKey(QString::fromLatin1(groups[g].title)));QVBoxLayout *bl=new QVBoxLayout(box);
  for(int i=0;i<groups[g].n;++i){QString u=QString::fromLatin1(groups[g].items[i].url);QPushButton *b=new QPushButton(trKey(QString::fromLatin1(groups[g].items[i].name)));bl->addWidget(b);connect(b,&QPushButton::clicked,&d,[u](){QDesktopServices::openUrl(QUrl(u));});}
  l.addWidget(box);
 }
 QDialogButtonBox b(QDialogButtonBox::Close);l.addWidget(&b);connect(&b,&QDialogButtonBox::rejected,&d,&QDialog::reject);d.exec();
}

// Plugins execute native code with the user's full privileges. Metadata is read without loading.
static QString pluginDir(){return appDataDir()+"/plugins";}
void Window::loadPlugins(){
 if(QCoreApplication::arguments().contains("--safe-mode")||!prefs.value("plugins/enabled",false).toBool())return;
 QDir dir(pluginDir());dir.mkpath(".");
 foreach(QString name,dir.entryList(QDir::Files|QDir::NoSymLinks)){
  QString path=dir.absoluteFilePath(name);
  if(QLibrary::isLibrary(path)&&bp::trusted(prefs,path))enablePlugin(path,false);
 }
}
bool Window::enablePlugin(const QString &path,bool interactive){
 QFileInfo info(path);
 if(!bp::pluginPathAllowed(path,pluginDir()))return false;
 if(!QLibrary::isLibrary(path))return false;
 QString before=bp::hashFile(path);if(before.isEmpty())return false;
 QPluginLoader *loader=new QPluginLoader(info.absoluteFilePath(),this);
 QJsonObject meta=loader->metaData();
 QJsonObject manifest=meta["MetaData"].toObject();
 if(!bp::pluginManifestValid(meta)){
  if(interactive)QMessageBox::warning(this,trKey("plugins"),trKey("invalid_plugin"));
  delete loader;return false;
 }
 if(!bp::trusted(prefs,path)){
  if(!interactive){delete loader;return false;}
  QByteArray bytes;if(!bp::readAsset(path,128*1024*1024,bytes)){delete loader;return false;}
  bp::Scan scan=bp::scanBinary(bytes);
  QMessageBox warning(QMessageBox::Warning,trKey("plugin_warning"),trKey("plugin_warning_text"),QMessageBox::Yes|QMessageBox::Cancel,this);
  warning.setTextFormat(Qt::PlainText);warning.setDefaultButton(QMessageBox::Cancel);
  warning.setInformativeText(QString::fromUtf8(QJsonDocument(manifest).toJson())+"\nSHA-256: "+before+"\n"+scan.format+"\n"+(scan.flags.isEmpty()?trKey("no_flags"):scan.flags.join("\n")));
  if(warning.exec()!=QMessageBox::Yes){delete loader;return false;}
  if(bp::hashFile(path)!=before){QMessageBox::warning(this,trKey("plugins"),trKey("plugin_changed"));delete loader;return false;}
  bp::trust(prefs,path,before);
 }
 // Recheck immediately before loading; native dependencies and same-user races cannot be sandboxed here.
 if(!bp::pluginPathAllowed(path,pluginDir())||bp::hashFile(path)!=before){delete loader;return false;}
 QObject *object=loader->instance();BunnyPadPlugin *plugin=qobject_cast<BunnyPadPlugin*>(object);
 if(!plugin||plugin->apiVersion()!=1){
  if(interactive)QMessageBox::warning(this,trKey("plugins"),loader->errorString());
  loader->unload();delete loader;return false;
 }
 QStringList names=plugin->actions();BunnyPadToolPlugin *tool=qobject_cast<BunnyPadToolPlugin*>(object);
 QStringList help=tool?tool->helpActions():QStringList();
 bool valid=names.size()<=64&&help.size()<=64;
 foreach(QString label,names+help)if(label.isEmpty()||label.size()>128||label.contains(QChar(0)))valid=false;
 if(!valid){loader->unload();delete loader;return false;}
 plugins.append(plugin);
 BunnyPadHighlightPlugin *syntax=qobject_cast<BunnyPadHighlightPlugin*>(object);
 if(syntax){
  offerLanguages(syntax->languages());
  changeLanguage(languagePicker->currentIndex());cur->languagePath.clear();selectLanguage();
 }

 foreach(QAction *n,pluginMenu->actions())if(n->objectName()=="no_plugins")pluginMenu->removeAction(n);
 for(int i=0;i<names.size();++i){QAction *a=pluginMenu->addAction(manifest["name"].toString()+": "+names[i]);connect(a,&QAction::triggered,this,[this,plugin,i](){
  BunnyPadToolPlugin *tool=qobject_cast<BunnyPadToolPlugin*>(dynamic_cast<QObject*>(plugin));
  if(tool){tool->runTool(i,edit->toPlainText(),this);return;}
  QString result=plugin->transform(i,edit->toPlainText());bp::Document d=cur->doc;d.text=result;QByteArray b;QString error;
  if(result.isNull())error=trKey("error_plugin_null_document");
  if(result.isNull()||!bp::encode(d,b,&error)){QMessageBox::warning(this,trKey("plugins"),error);return;}
  QTextCursor c(edit->document());c.select(QTextCursor::Document);c.insertText(result);
 });}
 if(tool){for(int i=0;i<help.size();++i){
  QAction *a=helpMenu->addAction(help[i]);
  connect(a,&QAction::triggered,this,[this,tool,i](){tool->showHelp(i,this);});
 }}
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
  if(!bp::pluginPathAllowed(p,pluginDir()))return;
  QString h=bp::hashFile(p);QPluginLoader loader(p);QJsonObject metadata=loader.metaData();
  if(!bp::pluginManifestValid(metadata)){QMessageBox::warning(this,trKey("plugins"),trKey("invalid_plugin"));return;}
  QByteArray bytes;if(!bp::readAsset(p,128*1024*1024,bytes))return;
  bp::Scan scan=bp::scanBinary(bytes);
  QMessageBox w(QMessageBox::Warning,trKey("plugin_warning"),trKey("plugin_warning_text"),QMessageBox::Yes|QMessageBox::Cancel,this);w.setDefaultButton(QMessageBox::Cancel);w.setTextFormat(Qt::PlainText);
  w.setInformativeText(QString::fromUtf8(QJsonDocument(metadata["MetaData"].toObject()).toJson())+"\nSHA-256: "+h+"\n"+scan.format+"\n"+(scan.flags.isEmpty()?trKey("no_flags"):scan.flags.join("\n")));
  if(w.exec()==QMessageBox::Yes&&bp::hashFile(p)==h){bp::trust(prefs,p,h);list.currentItem()->setText(QFileInfo(p).fileName()+" "+trKey("plugin_pinned_suffix"));}
 });
 QPushButton revoke(trKey("revoke_plugin"));layout.addWidget(&revoke);
 connect(&revoke,&QPushButton::clicked,&d,[this,&list](){if(!list.currentItem())return;bp::trust(prefs,list.currentItem()->data(Qt::UserRole).toString(),QString());list.currentItem()->setText(QFileInfo(list.currentItem()->data(Qt::UserRole).toString()).fileName()+" [untrusted]");});
 QDialogButtonBox buttons(QDialogButtonBox::Close);layout.addWidget(&buttons);
 connect(&buttons,&QDialogButtonBox::rejected,&d,&QDialog::reject);d.exec();prefs.setValue("plugins/enabled",enabled.isChecked());
}


void Window::offerLanguages(const QList<BunnyPadLanguage> &offered){
 if(offered.size()>32||languages.size()+offered.size()>128)return;
 QWidget validationWidget;QTextDocument validationDocument;RuleHighlighter validator(&validationDocument,&validationWidget);
 foreach(const BunnyPadLanguage &language,offered){
  bool duplicate=false;foreach(const BunnyPadLanguage &known,languages)if(known.id==language.id)duplicate=true;
  if(duplicate||language.id.isEmpty()||language.id.size()>64||language.name.isEmpty()||language.name.size()>80||
     language.extensions.size()>32||language.lineComment.size()>8)continue;
  bool valid=!language.id.contains(QChar(0))&&!language.name.contains(QChar(0))&&
   !language.lineComment.contains(QChar(0))&&!language.lineComment.contains('\n')&&!language.lineComment.contains('\r');
  foreach(QString extension,language.extensions)
   if(extension.size()>32||!QRegularExpression("^[A-Za-z0-9_+-]+$").match(extension).hasMatch())valid=false;
  if(!valid||!validator.setLanguage(language))continue;
  languages.append(language);languagePicker->addItem(language.name);
 }
}
void Window::applyLanguage(DocView *v,int index){
 v->language=index;v->highlightLimited=false;
 BunnyPadLanguage language;
 if(index>0&&index<=languages.size())language=languages[index-1];
 v->highlighter->setLanguage(language);
 if(v==cur){
  if(languagePicker&&languagePicker->currentIndex()!=index){QSignalBlocker block(languagePicker);languagePicker->setCurrentIndex(index);}
  updateStatus();
 }
}
void Window::changeLanguage(int index){applyLanguage(cur,index);}
void Window::selectLanguage(DocView *v){
 if(!v)v=cur;
 if(v->languagePath==v->doc.path&&!v->doc.path.isEmpty())return;
 v->languagePath=v->doc.path;QString extension=QFileInfo(v->doc.path).suffix();int selected=0;
 for(int i=0;i<languages.size()&&!selected;++i)
  foreach(QString ext,languages[i].extensions)if(ext.compare(extension,Qt::CaseInsensitive)==0&&!ext.isEmpty())selected=i+1;
 applyLanguage(v,selected);
}


void Window::zoom(int delta){
 QFont font=edit->font();int size=font.pointSize();if(size<1)size=11;
 font.setPointSize(qBound(6,size+delta,72));edit->setFont(font);prefs.setValue("font",font.toString());
}


// Watching the parent also catches atomic replacement and delete/recreate saves.
QString Window::documentHash(DocView *v)const{
 if(!v)v=cur;
 if(v->doc.path.isEmpty())return QString();
 QFileInfo info(v->doc.path);
 if(info.isSymLink())return "unsafe";
 if(!info.exists())return "missing";
 if(!info.isFile()||info.size()>bp::MaxBytes)return "unreadable";
 QString error;if(!bp::writablePath(v->doc.path,&error))return "unsafe";
 QString hash=bp::hashFile(v->doc.path);return hash.isEmpty()?QString("unreadable"):hash;
}
void Window::watchDocument(DocView *v){
 if(!v)v=cur;
 if(!v->diskWatcher.files().isEmpty())v->diskWatcher.removePaths(v->diskWatcher.files());
 if(!v->diskWatcher.directories().isEmpty())v->diskWatcher.removePaths(v->diskWatcher.directories());
 v->diskHash=documentHash(v);v->seenDiskHash=v->diskHash;
 if(v->doc.path.isEmpty())return;
 v->diskWatcher.addPath(QFileInfo(v->doc.path).absolutePath());
 if(!QFileInfo(v->doc.path).isSymLink()&&QFileInfo(v->doc.path).isFile())v->diskWatcher.addPath(v->doc.path);
}
bool Window::approveOverwrite(const QString &path){
 DocView *v=cur;
 if(!bp::samePath(path,v->doc.path)||v->doc.path.isEmpty()||v->diskHash.isEmpty())return true;
 QString now=documentHash(v);if(now==v->diskHash)return true;
 return QMessageBox::warning(this,trKey("external_change"),trKey("external_overwrite"),
  QMessageBox::Save|QMessageBox::Cancel,QMessageBox::Cancel)==QMessageBox::Save;
}
// Background tabs defer the prompt until they are shown, so no dialog edits another document.
void Window::checkDisk(DocView *v){
 if(!v)v=cur;
 if(!views.contains(v)||v->saveWorker||v->diskPrompt||v->doc.path.isEmpty())return;
 if(v!=cur){v->diskPending=true;return;}
 QString now=documentHash(v);if(now==v->seenDiskHash)return;
 v->seenDiskHash=now;
 if(!v->diskWatcher.files().contains(v->doc.path)&&!QFileInfo(v->doc.path).isSymLink()&&QFileInfo(v->doc.path).isFile())v->diskWatcher.addPath(v->doc.path);
 v->diskPrompt=true;
 QString message=trKey("external_reload");
 if(v->edit->document()->isModified())message+="\n"+trKey("reload_discards");
 if(QMessageBox::question(this,trKey("external_change"),message,
     QMessageBox::Yes|QMessageBox::No,QMessageBox::No)==QMessageBox::Yes){
  bp::Document fresh;QString error;
  if(bp::read(v->doc.path,fresh,&error))loadInto(v,fresh);
  else QMessageBox::warning(this,trKey("open"),error);
 }
 v->diskPrompt=false;
 // Keeping editor text does not accept the new disk baseline. Save will ask again.
}
