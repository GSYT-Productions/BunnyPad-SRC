// SPDX-License-Identifier: Apache-2.0
#include "window.h"
#include <QtTest>
#include <QStyleFactory>
#ifdef Q_OS_UNIX
#include <sys/stat.h>
#endif
class UiTests:public QObject{
 Q_OBJECT
 QTemporaryDir settings;
 Window *w;
 QString userDir;
private slots:
 void initTestCase(){
  QCoreApplication::setOrganizationName("BunnyPadTests");QCoreApplication::setApplicationName("BunnyPad_"+QUuid::createUuid().toString().remove('{').remove('}'));
  QSettings::setDefaultFormat(QSettings::IniFormat);QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,settings.path());
  QStandardPaths::setTestModeEnabled(true);userDir=QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)+"/BunnyPad";
 }
 void init(){QSettings s;s.clear();QFile::remove(userDir+"/recovery.json");w=new Window;}
 void cleanup(){w->recoveryTimer.stop();delete w;QDir(userDir).removeRecursively();}
 void cleanupTestCase(){QDir(userDir).removeRecursively();}


 void systemThemeFollowsPalette(){
  QStyle *fusion=QStyleFactory::create("Fusion");QVERIFY(fusion);qApp->setStyle(fusion);
  QPalette dark;dark.setColor(QPalette::Window,QColor(32,32,32));dark.setColor(QPalette::WindowText,Qt::white);dark.setColor(QPalette::Base,QColor(20,20,20));dark.setColor(QPalette::Text,Qt::white);dark.setColor(QPalette::AlternateBase,QColor(45,45,45));
  qApp->setPalette(dark);
  w->prefs.setValue("system_theme",true);w->applyTheme();
  QVERIFY(qApp->styleSheet().isEmpty());
  QCOMPARE(w->edit->palette().color(QPalette::Base).lightness()<60,true);
  QVERIFY(w->edit->palette().color(QPalette::Text).lightness()>200);
  w->prefs.setValue("system_theme",false);w->applyTheme();
  QVERIFY(!qApp->styleSheet().isEmpty());
 }
 void highlighting(){
  BunnyPadLanguage l;l.rules<<BunnyPadHighlightRule("/\\*","comment","\\*/",1)
   <<BunnyPadHighlightRule("\\bTHUMP\\b","keyword");
  QVERIFY(w->highlighter->setLanguage(l));
  w->edit->setPlainText("/* first\nsecond */ THUMP\nTHUMP");w->highlighter->rehighlight();
  QTextBlock b=w->edit->document()->firstBlock();QCOMPARE(b.userState(),1);b=b.next();QCOMPARE(b.userState(),0);
  QVERIFY(!b.layout()->formats().isEmpty());
  w->edit->setPlainText("/* first\n\nsecond */ THUMP");w->highlighter->rehighlight();
  QCOMPARE(w->edit->document()->firstBlock().next().userState(),1);
  QCOMPARE(w->edit->document()->lastBlock().userState(),0);
  QVERIFY(w->applyQss("QWidget#syntax_keyword { color: #123456; }"));
  w->highlighter->rehighlight();QTextBlock last=w->edit->document()->lastBlock();
  QCOMPARE(last.layout()->formats().last().format.foreground().color(),QColor("#123456"));
  QVERIFY(!w->edit->document()->isUndoAvailable()); // highlighting is not an edit
  l.rules.clear();l.rules<<BunnyPadHighlightRule("(*LIMIT_MATCH=999999)a","keyword");QVERIFY(!w->highlighter->setLanguage(l));
  l.rules.clear();l.rules<<BunnyPadHighlightRule("(a+)+$","keyword");QVERIFY(w->highlighter->setLanguage(l));
  QElapsedTimer timer;timer.start();w->edit->setPlainText(QString(2000,'a')+"!");w->highlighter->rehighlight();
  QVERIFY(timer.elapsed()<1000);QVERIFY(w->highlighter->isLimited());
  l.rules.clear();l.rules<<BunnyPadHighlightRule("a","keyword");QVERIFY(w->highlighter->setLanguage(l));
  w->edit->setPlainText(QString(4097,'a'));w->highlighter->rehighlight();QVERIFY(w->highlighter->isLimited());
  QVERIFY(w->highlighter->setLanguage(l));w->edit->setPlainText(QString(1024*1024+1,'a'));w->highlighter->rehighlight();QVERIFY(w->highlighter->isLimited());
 }

 void duplicatePathsAndGuardedBaselines(){
  QTemporaryDir dir;QString path=dir.path()+"/doc",error;QVERIFY(bp::atomicWrite(path,"original",&error));
  w->setTabsPreference(true);QVERIFY(w->open(path));DocView *first=w->cur;
  first->edit->insertPlainText("unsaved");
  QVERIFY(w->open(dir.path()+"/./doc"));QCOMPARE(w->cur,first);QCOMPARE(w->views.size(),1);
#ifdef Q_OS_UNIX
  QString link=dir.path()+"/alias";QVERIFY(QFile::link(path,link));
  QVERIFY(w->open(link));QCOMPARE(w->cur,first);QCOMPARE(w->views.size(),1);
#endif
  DocView *second=w->newTab();second->edit->setPlainText("second");
  bp::Document pending;pending.path=path;pending.text="clobber";QElapsedTimer clock;clock.start();
  QTimer dismiss;connect(&dismiss,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->accept();});dismiss.start(5);
  QVERIFY(!w->startSave(second,pending,false,clock));dismiss.stop();
  bp::Document disk;QVERIFY(bp::read(path,disk,&error));QCOMPARE(disk.text,QString("original"));
  // Force the read/watch race deterministically. The baseline must be bytes read.
  QVERIFY(bp::atomicWrite(path,"newer",&error));w->loadInto(second,disk);
  QCOMPARE(second->diskHash,disk.diskFingerprint);QVERIFY(second->diskHash!=w->documentHash(second));
  second->doc.path.clear();w->setCurrent(first);
#ifdef Q_OS_UNIX
  QVERIFY(QFile::remove(path));QVERIFY(QFile::link(link,path)); // a link cycle must not be read
  QCOMPARE(w->documentHash(first),QString("unsafe"));QVERIFY(!bp::read(path,disk,&error));
#endif
 }
 void hostileRecoveryDuplicates(){
  QTemporaryDir dir;QString path=dir.path()+"/doc",error;QVERIFY(bp::atomicWrite(path,"disk",&error));
  bp::SessionEntry a;a.dirty=true;a.document.path=path;a.document.text="first";
  bp::SessionEntry b=a;b.document.path=dir.path()+"/./doc";b.document.text="second";
  bp::SessionEntry c=a;c.dirty=false;c.document.text.clear();
  QVERIFY(bp::saveSessions(w->recoveryPath,QList<bp::SessionEntry>()<<a<<b<<c,2,&error));
  QTimer yes;connect(&yes,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->button(QMessageBox::Yes)->click();});yes.start(5);w->recover();yes.stop();
  QCOMPARE(w->views.size(),2);QCOMPARE(w->cur->doc.path,path);
  QCOMPARE(w->cur->diskHash,QString("recovery-unknown"));
  DocView *other=w->views[1];QVERIFY(other->doc.path.isEmpty());QCOMPARE(other->edit->toPlainText(),QString("second"));
  QTimer cancel;connect(&cancel,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->button(QMessageBox::Cancel)->click();});cancel.start(5);
  QVERIFY(!w->save());cancel.stop();
 }
 void pdfAtomicOutput(){
  QTemporaryDir dir;QString error,path=dir.path()+"/out.pdf";
  w->edit->setPlainText("<script>plain text, not HTML</script>");
  QVERIFY2(w->exportPdf(path,&error),qPrintable(error));QFile pdf(path);QVERIFY(pdf.open(QIODevice::ReadOnly));QVERIFY(pdf.read(5)=="%PDF-");pdf.close();
  w->cur->doc.path=path;QVERIFY(!w->exportPdf(path,&error));w->cur->doc.path.clear();
#ifdef Q_OS_UNIX
  QString link=dir.path()+"/link";QVERIFY(QFile::link(path,link));QVERIFY(!w->exportPdf(link,&error));
#endif
  QVERIFY(!w->exportPdf(dir.path(),&error));QVERIFY(!w->exportPdf(dir.path()+"/missing/out",&error));
 }
 void languageDescriptorIsolation(){
  int before=w->languages.size();BunnyPadLanguage l;l.id="bad";l.name="bad";l.extensions<<QString(33,'a');
  l.rules<<BunnyPadHighlightRule("x","keyword");w->offerLanguages(QList<BunnyPadLanguage>()<<l);QCOMPARE(w->languages.size(),before);
  l.extensions=QStringList()<<"test";l.lineComment="\n";w->offerLanguages(QList<BunnyPadLanguage>()<<l);QCOMPARE(w->languages.size(),before);
  l.lineComment="#";w->offerLanguages(QList<BunnyPadLanguage>()<<l);QCOMPARE(w->languages.size(),before+1);
  // Offering rules must not replace the active tab's chosen language.
  w->edit->setPlainText("x");w->highlighter->rehighlight();QVERIFY(w->edit->document()->firstBlock().layout()->formats().isEmpty());
 }
 void regexBudgetsAndMalformedRules(){
  QTextDocument doc;QWidget widget;RuleHighlighter h(&doc,&widget);BunnyPadLanguage l;
  l.rules<<BunnyPadHighlightRule("(*LIMIT_MATCH=999999)a","keyword");QVERIFY(!h.setLanguage(l));
  l.rules[0].pattern="[";QVERIFY(!h.setLanguage(l));
  l.rules[0].pattern=QString(513,'a');QVERIFY(!h.setLanguage(l));
  l.rules[0].pattern="a";l.rules[0].endPattern="b";QVERIFY(!h.setLanguage(l));
  l.rules[0].state=1;l.rules<<l.rules[0];QVERIFY(!h.setLanguage(l));
  l.rules.clear();for(int i=0;i<65;++i)l.rules<<BunnyPadHighlightRule("a","keyword");
  QVERIFY(!h.setLanguage(l));
  l.rules.clear();l.rules<<BunnyPadHighlightRule("(a+)+$","keyword");QVERIFY(h.setLanguage(l));
  QElapsedTimer clock;clock.start();doc.setPlainText(QString(4090,'a')+"!");h.rehighlight();QVERIFY(clock.elapsed()<1500);
  doc.setPlainText(QString(4097,'a'));h.rehighlight();QVERIFY(h.isLimited());QVERIFY(doc.firstBlock().layout()->formats().isEmpty());
  doc.setPlainText("a");QVERIFY(h.setLanguage(l));QVERIFY(!h.isLimited());
  doc.setPlainText(QString(1024*1024+1,'a'));h.rehighlight();QVERIFY(h.isLimited());
 }
 void replacedWatcherInput(){
#ifdef Q_OS_UNIX
  QTemporaryDir dir;QString path=dir.path()+"/doc",error;QVERIFY(bp::atomicWrite(path,"original",&error));QVERIFY(w->open(path));
  QVERIFY(QFile::remove(path));QVERIFY(::mkfifo(QFile::encodeName(path).constData(),0600)==0);
  QTimer yes;connect(&yes,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->accept();});yes.start(5);
  QElapsedTimer clock;clock.start();w->checkDisk();yes.stop();QVERIFY(clock.elapsed()<1000);
  QCOMPARE(w->edit->toPlainText(),QString("original"));QVERIFY(!w->cur->diskPrompt);
  QVERIFY(!bp::save(w->cur->doc,&error));QVERIFY(QFile::remove(path));
#endif
 }
 void lineTools(){
  w->edit->setPlainText("one\n  two\nthree");
  QTextCursor c(w->edit->document()->findBlockByNumber(1));c.setPosition(c.position()+3);w->edit->setTextCursor(c);
  w->edit->duplicateLine();QCOMPARE(w->edit->toPlainText(),QString("one\n  two\n  two\nthree"));
  w->edit->undo();QCOMPARE(w->edit->toPlainText(),QString("one\n  two\nthree"));
  w->edit->setTextCursor(QTextCursor(w->edit->document()->findBlockByNumber(1)));
  w->edit->moveLine(-1);QCOMPARE(w->edit->toPlainText(),QString("  two\none\nthree"));QCOMPARE(w->edit->textCursor().blockNumber(),0);
  w->edit->moveLine(1);QCOMPARE(w->edit->toPlainText(),QString("one\n  two\nthree"));
  w->edit->selectAll();w->edit->toggleComment("~");QCOMPARE(w->edit->toPlainText(),QString("~one\n  ~two\n~three"));
  w->edit->selectAll();w->edit->toggleComment("~");QCOMPARE(w->edit->toPlainText(),QString("one\n  two\nthree"));
  w->edit->undo();QCOMPARE(w->edit->toPlainText(),QString("~one\n  ~two\n~three"));
  w->edit->setPlainText("()");w->edit->moveCursor(QTextCursor::Start);
  QCOMPARE(w->edit->extraSelections().size(),3);
  w->edit->setPlainText("last");w->edit->moveCursor(QTextCursor::End);w->edit->duplicateLine();
  QCOMPARE(w->edit->toPlainText(),QString("last\nlast"));
 }
 void zoomAndSelection(){
  w->edit->setPlainText("hello");QTextCursor c=w->edit->textCursor();c.setPosition(1);c.setPosition(4,QTextCursor::KeepAnchor);w->edit->setTextCursor(c);
  QVERIFY(w->statusBar()->currentMessage().contains("Selected 3"));
  w->zoom(1);
  QCOMPARE(w->prefs.value("font").toString(),w->edit->font().toString());
  for(int i=0;i<100;++i)w->zoom(-1);
  QCOMPARE(w->edit->font().pointSize(),6);
  for(int i=0;i<100;++i)w->zoom(1);
  QCOMPARE(w->edit->font().pointSize(),72);
  QMimeData mime;QTemporaryDir dir;QString path=dir.path()+"/drop.txt",error;QVERIFY(bp::atomicWrite(path,"dropped",&error));
  mime.setUrls(QList<QUrl>()<<QUrl::fromLocalFile(path));QSignalSpy dropped(w->edit,SIGNAL(fileDropped(QString)));
  w->edit->document()->setModified(false);
  QDragEnterEvent enter(QPoint(1,1),Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);QApplication::sendEvent(w->edit->viewport(),&enter);QVERIFY(enter.isAccepted());
  QDropEvent drop(QPointF(1,1),Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);QApplication::sendEvent(w->edit->viewport(),&drop);
  QCOMPARE(dropped.size(),1);QCOMPARE(w->edit->toPlainText(),QString("dropped"));
 }
 void externalChanges(){
  QTemporaryDir dir;QString path=dir.path()+"/watched.txt",error;
  QVERIFY(bp::atomicWrite(path,"original",&error));QVERIFY(w->open(path));QString original=w->cur->diskHash;
  QVERIFY(bp::atomicWrite(path,"external",&error));
  bool saw=false;QTimer dismiss;connect(&dismiss,&QTimer::timeout,[&saw](){
   QMessageBox *box=qobject_cast<QMessageBox*>(QApplication::activeModalWidget());
   if(box){saw=true;box->button(QMessageBox::No)->click();}
  });dismiss.start(5);
  w->checkDisk();QVERIFY(saw);QCOMPARE(w->edit->toPlainText(),QString("original"));QCOMPARE(w->cur->diskHash,original);
  dismiss.stop();
  QTimer cancel;connect(&cancel,&QTimer::timeout,[](){if(QMessageBox *box=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))box->button(QMessageBox::Cancel)->click();});cancel.start(5);
  QVERIFY(!w->save());cancel.stop();
  bp::Document disk;QVERIFY(bp::read(path,disk,&error));QCOMPARE(disk.text,QString("external"));
  w->edit->insertPlainText("unsaved");w->cur->seenDiskHash.clear();
  QTimer reload;connect(&reload,&QTimer::timeout,[](){if(QMessageBox *box=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))box->button(QMessageBox::Yes)->click();});reload.start(5);
  w->checkDisk();reload.stop();QCOMPARE(w->edit->toPlainText(),QString("external"));QVERIFY(!w->edit->document()->isModified());
  QVERIFY(w->cur->diskHash!=original);
  QVERIFY(QFile::remove(path));dismiss.start(5);w->checkDisk();dismiss.stop();
  QCOMPARE(w->edit->toPlainText(),QString("external"));cancel.start(5);QVERIFY(!w->save());cancel.stop();QVERIFY(!QFileInfo(path).exists());
 }
 void editing(){
  w->edit->setPlainText("Needle needle needle");w->query->setText("needle");w->caseSensitive->setChecked(true);w->edit->moveCursor(QTextCursor::Start);
  QVERIFY(w->find());QCOMPARE(w->edit->textCursor().selectionStart(),7);
  w->replacement->setText("thread");w->replaceOne();QCOMPARE(w->edit->toPlainText(),QString("Needle thread needle"));
  w->caseSensitive->setChecked(false);w->replaceAll();QCOMPARE(w->edit->toPlainText(),QString("thread thread thread"));w->edit->undo();QCOMPARE(w->edit->toPlainText(),QString("Needle thread needle"));
 }
 void terminatingReplace(){
  w->edit->setPlainText("aa");w->query->setText("a");w->replacement->setText("aa");w->replaceAll();QCOMPARE(w->edit->toPlainText(),QString("aaaa"));
  w->regex->setChecked(true);w->query->setText("(?=a)");w->replacement->setText(".");w->replaceAll();QCOMPARE(w->edit->toPlainText(),QString(".a.a.a.a"));
  w->query->setText("[");QString before=w->edit->toPlainText();w->replaceAll();QCOMPARE(w->edit->toPlainText(),before);QVERIFY(!w->findState->text().isEmpty());
 }
 void themeSpecialFile(){
#ifdef Q_OS_UNIX
  QString fifo=userDir+"/assets/qss/stylesheet.qss";QFile::remove(fifo);
  QVERIFY(::mkfifo(QFile::encodeName(fifo).constData(),0600)==0);
  QElapsedTimer elapsed;elapsed.start();w->applyTheme();
  QVERIFY(elapsed.elapsed()<1000);QVERIFY(!w->currentQss.isEmpty());
#endif
 }
 void hostileFindAndReplace(){
  w->regex->setChecked(true);w->query->setText("(a+)+$");
  QString text=QString(4000,'a')+"!";w->edit->setPlainText(text);
  QElapsedTimer clock;clock.start();QVERIFY(!w->find());w->replaceAll();
  QVERIFY(clock.elapsed()<2000);QCOMPARE(w->edit->toPlainText(),text);
  w->query->setText("(*LIMIT_MATCH=999999999)(a+)+$");QVERIFY(!w->find());
  QVERIFY(w->findState->text().contains("control verbs"));
  w->query->setText("a");w->edit->setPlainText(QString(65537,'a'));QVERIFY(!w->find());
  QVERIFY(w->findState->text().contains("64 Ki"));
  w->regex->setChecked(false);w->replacement->setText("xx");
  text=QString(10001,'a');w->edit->setPlainText(text);w->replaceAll();
  QCOMPARE(w->edit->toPlainText(),text);QVERIFY(w->findState->text().contains("No changes"));
  text=QString(600,'a');w->edit->setPlainText(text);w->replacement->setText(QString(32767,'x'));
  w->replaceAll();QCOMPARE(w->edit->toPlainText(),text);
  w->query->setText("(*not a verb");w->edit->setPlainText("(*not a verb");
  w->edit->moveCursor(QTextCursor::Start);QVERIFY(w->find()); // literal remains literal
 }
 void openSaveRecovery(){
  QTemporaryDir dir;QString path=dir.path()+"/doc",error;QByteArray bytes=QByteArray::fromHex("fffe61000d000a006200");
  QVERIFY(bp::atomicWrite(path,bytes,&error));QVERIFY(w->open(path));QVERIFY(w->cur->doc.text.isEmpty());QCOMPARE(w->cur->doc.encoding,QString("utf-16-le"));QVERIFY(w->save());QFile f(path);QVERIFY(f.open(QIODevice::ReadOnly));QCOMPARE(f.readAll(),bytes);
  w->edit->insertPlainText("x");w->snapshot();QVERIFY(w->cur->doc.text.isEmpty());bp::Document recovered;QVERIFY(bp::loadSession(w->recoveryPath,recovered,&error));QCOMPARE(recovered.text,w->edit->toPlainText());QCOMPARE(recovered.path,path);
  QVERIFY(w->save());QVERIFY(!QFileInfo(w->recoveryPath).exists());QVERIFY(w->prefs.value("recent").toStringList().contains(path));
 }
 void asynchronousSave(){
  QTemporaryDir dir;w->cur->doc.path=dir.path()+"/async";
  w->edit->setPlainText(QString(1024*1024,'a')+QString::fromUtf8("🐇\n"));
  QString snapshot=w->edit->toPlainText();
  QVERIFY(w->save(false,true));QVERIFY(w->cur->saveWorker);
  QVERIFY(!w->save(false,true));QVERIFY(!w->maybeSave());
  QVERIFY(!w->open(w->cur->doc.path));
  QCloseEvent closing;w->closeEvent(&closing);QVERIFY(!closing.isAccepted());
  w->edit->insertPlainText("new edit");w->snapshot();
  QTRY_VERIFY(!w->cur->saveWorker);QVERIFY(w->lastSaveOk);
  bp::Document disk;QString error;QVERIFY(bp::read(w->cur->doc.path,disk,&error));QCOMPARE(disk.text,snapshot);
  QVERIFY(w->edit->document()->isModified());QVERIFY(QFileInfo(w->recoveryPath).exists());
  QVERIFY(w->menuBar()->isEnabled());QVERIFY(w->tools->isEnabled());
  QVERIFY(w->save(false,true));QTRY_VERIFY(!w->cur->saveWorker);QVERIFY(w->lastSaveOk);
  QVERIFY(!w->edit->document()->isModified());QVERIFY(!QFileInfo(w->recoveryPath).exists());
 }
 void tabsDefaultOff(){
  QVERIFY(!w->tabsOn);QVERIFY(!w->prefs.value("tabs_enabled",false).toBool());QVERIFY(w->tabs->bar()->isHidden());
  w->newDocument();QCOMPARE(w->views.size(),1);
 }
 void tabsLifecycle(){
  QVERIFY(!w->setTabsPreference(true));QVERIFY(w->tabsOn);
  w->newTab();w->newTab();QCOMPARE(w->tabs->count(),3);
  w->edit->setPlainText("two");
  DocView *third=w->cur;w->tabs->setCurrentIndex(0);QVERIFY(w->cur!=third);
  QTimer dismiss;connect(&dismiss,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->button(QMessageBox::Discard)->click();});
  w->cycleTab(-1);QCOMPARE(w->cur,third);w->cycleTab(1);QCOMPARE(w->tabs->currentIndex(),0);
  third->edit->document()->setModified(true);
  dismiss.start(5);QVERIFY(w->closeTab(third));dismiss.stop();QCOMPARE(w->tabs->count(),2);
  QVERIFY(w->closeOthers(w->cur));QCOMPARE(w->tabs->count(),1);
  w->newTab();QVERIFY(w->setTabsPreference(false));QVERIFY(w->tabsOn);QVERIFY(!w->prefs.value("tabs_enabled",true).toBool());
 }
 void tabsRecoveryAndOrder(){
  QTemporaryDir dir;QString error;QString named=dir.path()+"/named.txt";QVERIFY(bp::atomicWrite(named,"clean",&error));
  w->setTabsPreference(true);
  w->edit->setPlainText("alpha unnamed");w->edit->document()->setModified(true);
  QVERIFY(w->open(named));
  DocView *c=w->newTab();c->edit->setPlainText("gamma unnamed");c->edit->document()->setModified(true);
  QCOMPARE(w->tabs->count(),3);
  w->tabs->bar()->moveTab(0,2);
  QStringList before;foreach(DocView *x,w->orderedViews())before<<(x->doc.path.isEmpty()?x->edit->toPlainText():x->doc.path);
  QCOMPARE(before.size(),3);QCOMPARE(before[0],QString(named));
  w->tabs->setCurrentIndex(2);w->snapshot();QVERIFY(QFileInfo(w->recoveryPath).exists());
  w->recoveryTimer.stop();delete w;w=0;
  QTimer yes;connect(&yes,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->button(QMessageBox::Yes)->click();});
  yes.start(5);w=new Window;yes.stop();
  QVERIFY(w->tabsOn);QCOMPARE(w->tabs->count(),3);
  QStringList after;foreach(DocView *x,w->orderedViews())after<<(x->doc.path.isEmpty()?x->edit->toPlainText():x->doc.path);
  QCOMPARE(after,before);
  QVERIFY(w->orderedViews()[1]->edit->document()->isModified());QVERIFY(!w->orderedViews()[0]->edit->document()->isModified());
  QCOMPARE(w->tabs->currentIndex(),2);
 }
 void tabsAsyncIsolation(){
  QTemporaryDir dir;w->setTabsPreference(true);
  w->cur->doc.path=dir.path()+"/first";w->edit->setPlainText(QString(2*1024*1024,'a'));w->edit->document()->setModified(true);
  DocView *first=w->cur;
  DocView *second=w->newTab();second->edit->setPlainText("second edit");second->edit->document()->setModified(true);
  w->tabs->setCurrentIndex(0);
  QVERIFY(w->save(false,true));QVERIFY(first->saveWorker);
  w->tabs->setCurrentIndex(1);QVERIFY(w->cur==second);
  QVERIFY(w->menuBar()->isEnabled());
  QVERIFY(!w->closeTab(first));QVERIFY(w->views.contains(first));
  QTRY_VERIFY(!first->saveWorker);QVERIFY(w->lastSaveOk);
  QVERIFY(!first->edit->document()->isModified());QVERIFY(second->edit->document()->isModified());
  QVERIFY(second->doc.path.isEmpty());QCOMPARE(second->edit->toPlainText(),QString("second edit"));
  bp::Document disk;QString err;QVERIFY(bp::read(first->doc.path,disk,&err));QCOMPARE(disk.text.size(),2*1024*1024);
  QVERIFY(QDir(dir.path()).entryList(QDir::Files).size()==1);
  // Closing an unrelated tab mid-save must not touch the saving document.
  w->tabs->setCurrentIndex(0);first->edit->insertPlainText("b");QVERIFY(w->save(false,true));
  QVERIFY(!w->closeTab(first));w->tabs->setCurrentIndex(1);
  QTRY_VERIFY(!first->saveWorker);QTRY_VERIFY(!first->edit->document()->isModified());QVERIFY(w->closeTab(first));QCOMPARE(w->tabs->count(),1);QVERIFY(w->cur==second);
 }
 void pythonJsonHighlighting(){
  w->edit->setPlainText("x");
  int py=-1,js=-1;for(int i=0;i<w->languages.size();++i){if(w->languages[i].id=="python")py=i;if(w->languages[i].id=="json")js=i;}
  QVERIFY(py>=0&&js>=0);
  QVERIFY(w->languages[py].extensions.contains("pyw"));QVERIFY(w->languages[js].extensions.contains("json"));
  w->highlighter->setLanguage(w->languages[py]);
  w->edit->setPlainText("s = rb'''a\nTrue\n''' # c\ndef foo(): pass\n");w->highlighter->rehighlight();
  QTextBlock b=w->edit->document()->firstBlock();QVERIFY(b.userState()!=0&&b.userState()!=-1);
  QTextBlock mid=b.next();QVERIFY(mid.userState()!=0&&mid.userState()!=-1);
  QVERIFY(mid.next().userState()<=0);
  QVERIFY(!mid.layout()->formats().isEmpty());
  QVERIFY(w->applyQss("QWidget#syntax_function { color: #123456; } "
   "QWidget#syntax_string { color: #234567; } "
   "QWidget#syntax_number { color: #345678; } "
   "QWidget#syntax_keyword { color: #456789; }"));
  QVERIFY(w->highlighter->setLanguage(w->languages[js]));
  w->edit->setPlainText("{\"k\": \"v\", \"n\": 1.5, \"t\": true}");w->highlighter->rehighlight();
  auto f=w->edit->document()->firstBlock().layout()->formats();
  QVERIFY(f.size()>=6);
  const QString text=w->edit->toPlainText();
  const int offsets[]={int(text.indexOf("k")),int(text.indexOf("v")),int(text.indexOf("1.5")),int(text.indexOf("true"))};
  const char *colors[]={"#123456","#234567","#345678","#456789"};
  for(int i=0;i<4;++i){
   QVERIFY(offsets[i]>=0);bool found=false;
   foreach(const QTextLayout::FormatRange &range,f){
    if(offsets[i]>=range.start&&offsets[i]<range.start+range.length){
     QCOMPARE(range.format.foreground().color(),QColor(colors[i]));
     if(i==3)QCOMPARE(range.format.fontWeight(),int(QFont::Bold));
     found=true;break;
    }
   }
   QVERIFY(found);
  }
 }
 void asynchronousSaveError(){
  QTemporaryDir dir;w->cur->doc.path=dir.path()+"/doc";w->cur->doc.encoding="latin-1";w->edit->setPlainText(QString::fromUtf8("keep edits 🐇"));w->edit->document()->setModified(true);
  QTimer dismiss;connect(&dismiss,&QTimer::timeout,[](){foreach(QWidget *widget,QApplication::topLevelWidgets())if(QMessageBox *box=qobject_cast<QMessageBox*>(widget))box->accept();});dismiss.start(5);
  QVERIFY(w->save(false,true));QTRY_VERIFY(!w->cur->saveWorker);
  QVERIFY(!w->lastSaveOk);QVERIFY(w->edit->document()->isModified());QVERIFY(w->menuBar()->isEnabled());
 }
 void themes(){
  QString path=userDir+"/assets/qss/stylesheet.qss",other=userDir+"/assets/qss/old-default-stylesheet.qss",error;
  QVERIFY(QFileInfo(path).exists());QVERIFY(QFileInfo(other).exists());QFile pristine(":/qss/stylesheet.qss");QVERIFY(pristine.open(QIODevice::ReadOnly));QByteArray original=pristine.readAll();
  QCOMPARE(w->currentQss,QString::fromUtf8(original));QVERIFY(w->menuBar()->styleSheet().isEmpty());
  QByteArray custom="QPlainTextEdit { color: #123456; background-color: #f0f0f0; }\n";QVERIFY(bp::atomicWrite(path,custom,&error));w->applyTheme();QCOMPARE(w->currentQss,QString::fromUtf8(custom));
  QFile::remove(other);w->applyTheme();QVERIFY(QFileInfo(other).exists());QFile current(path);QVERIFY(current.open(QIODevice::ReadOnly));QCOMPARE(current.readAll(),custom);current.close();
  QVERIFY(bp::atomicWrite(path,QByteArray(),&error));w->applyTheme();QCOMPARE(w->currentQss,QString::fromUtf8(original));
  QVERIFY(bp::atomicWrite(path,"QWidget {",&error));w->applyTheme();QCOMPARE(w->currentQss,QString::fromUtf8(original));
  QFile::remove(path);w->applyTheme();QVERIFY(current.open(QIODevice::ReadOnly));QCOMPARE(current.readAll(),original);current.close();
  QString previous=w->currentQss;QVERIFY(!w->applyQss("QWidget { this is invalid }",&error));QCOMPARE(w->currentQss,previous);
  QMetaObject::invokeMethod(w->tools,"topLevelChanged",Qt::DirectConnection,Q_ARG(bool,true));QCOMPARE(w->tools->objectName(),QString("FloatingWindow"));
  QMetaObject::invokeMethod(w->tools,"topLevelChanged",Qt::DirectConnection,Q_ARG(bool,false));QVERIFY(w->tools->objectName().isEmpty());
 }
 void resetThemeDeletesUserStylesheet(){
  QString path=userDir+"/assets/qss/stylesheet.qss",error;
  QVERIFY(bp::atomicWrite(path,"QPlainTextEdit { color: #123456; }\n",&error));
  w->prefs.setValue("system_theme",true);w->applyTheme();
  QVERIFY(w->resetTheme(&error));
  QFile pristine(":/qss/stylesheet.qss");QVERIFY(pristine.open(QIODevice::ReadOnly));
  QFile cur(path);QVERIFY(cur.open(QIODevice::ReadOnly));QCOMPARE(cur.readAll(),pristine.readAll());
  QVERIFY(!w->prefs.value("system_theme",false).toBool());
  QVERIFY(!w->currentQss.contains("123456"));
 }
 void pluginDirectoryIsolation(){
#ifdef Q_OS_UNIX
  QTemporaryDir elsewhere;QString dir=userDir+"/plugins";QDir(dir).removeRecursively();
  QVERIFY(QFile::link(elsewhere.path(),dir));
  QDir built(QCoreApplication::applicationDirPath()+"/plugins");QStringList files=built.entryList(QDir::Files);QString source;
  foreach(QString f,files)if(QLibrary::isLibrary(f)&&f.contains("bunnypad_sample"))source=built.absoluteFilePath(f);
  QVERIFY(!source.isEmpty());QString dest=dir+"/"+QFileInfo(source).fileName();QVERIFY(QFile::copy(source,dest));
  bp::trust(w->prefs,dest,bp::hashFile(dest));QVERIFY(!w->enablePlugin(dest,false));QVERIFY(w->plugins.isEmpty());QVERIFY(QFile::remove(dir));
#endif
 }
 void bnucodePlugin(){
  QDir built(QCoreApplication::applicationDirPath()+"/plugins");QString source;
  foreach(QString f,built.entryList(QDir::Files))if(QLibrary::isLibrary(f)&&f.contains("bunnypad_bnucode"))source=built.absoluteFilePath(f);
  QVERIFY(!source.isEmpty());QString dir=userDir+"/plugins";QDir().mkpath(dir);
  QString dest=dir+"/"+QFileInfo(source).fileName();QVERIFY(QFile::copy(source,dest));
  w->prefs.setValue("plugins/enabled",true);w->loadPlugins();QVERIFY(w->plugins.isEmpty());
  bp::trust(w->prefs,dest,bp::hashFile(dest));w->loadPlugins();QCOMPARE(w->plugins.size(),1);
  QVERIFY(!w->pluginMenu->actions().isEmpty());
  QCOMPARE(w->languages.size(),3);
  QTemporaryDir files;QString path=files.path()+"/test.BNU",error;
  QVERIFY(bp::atomicWrite(path,"THUMP 42",&error));QVERIFY(w->open(path));
  QCOMPARE(w->languagePicker->currentIndex(),3);w->highlighter->rehighlight();
  QVERIFY(!w->highlighter->isLimited());QVERIFY(!w->edit->document()->firstBlock().layout()->formats().isEmpty());
  w->languagePicker->setCurrentIndex(0);w->highlighter->rehighlight();
  QVERIFY(w->edit->document()->firstBlock().layout()->formats().isEmpty());
  w->newDocument();QCOMPARE(w->languagePicker->currentIndex(),0);
  QString code="BURROW \"x\"\nTHUMP 42\nFLOP";w->edit->setPlainText(code);w->edit->document()->setModified(false);
  QTextCursor cursor=w->edit->textCursor();cursor.setPosition(3);w->edit->setTextCursor(cursor);
  QString shown;
  QTimer close;connect(&close,&QTimer::timeout,[&shown](){
   QDialog *dialog=qobject_cast<QDialog*>(QApplication::activeModalWidget());
   if(dialog){QPlainTextEdit *text=dialog->findChild<QPlainTextEdit*>();if(text){shown=text->toPlainText();dialog->accept();}}
  });close.start(5);
  w->pluginMenu->actions().first()->trigger();QCOMPARE(shown,QString("42\n"));
  QCOMPARE(w->edit->toPlainText(),code);QVERIFY(!w->edit->document()->isModified());QCOMPARE(w->edit->textCursor().position(),3);
  QAction *help=0;foreach(QAction *a,w->helpMenu->actions())if(a->text()=="bnucode docs")help=a;
  QVERIFY(help);help->trigger();QVERIFY(shown.contains("# bnucode"));QVERIFY(shown.contains("Limits and safety"));
 }
 void malformedNativePlugins(){
  QDir built(QCoreApplication::applicationDirPath()+"/test-fixtures");
  QString dir=userDir+"/plugins";QDir().mkpath(dir);
  foreach(QString name,QStringList()<<"bad_version"<<"bad_actions"<<"null_result"){
   QString source;
   foreach(QString f,built.entryList(QDir::Files))if(f.contains(name)&&QLibrary::isLibrary(f))source=built.absoluteFilePath(f);
   QVERIFY(!source.isEmpty());QString dest=dir+"/"+QFileInfo(source).fileName();QVERIFY(QFile::copy(source,dest));
   bp::trust(w->prefs,dest,bp::hashFile(dest));
   bool loaded=w->enablePlugin(dest,false);
   if(name!="null_result"){QVERIFY(!loaded);QVERIFY(w->plugins.isEmpty());continue;}
   QVERIFY(loaded);QCOMPARE(w->plugins.size(),1);w->edit->setPlainText("must not disappear");
   QTimer dismiss;connect(&dismiss,&QTimer::timeout,[](){if(QMessageBox *b=qobject_cast<QMessageBox*>(QApplication::activeModalWidget()))b->accept();});dismiss.start(5);
   w->pluginMenu->actions().first()->trigger();dismiss.stop();QCOMPARE(w->edit->toPlainText(),QString("must not disappear"));
  }
 }
 void hostileFileDrops(){
  QTemporaryDir dir;QString path=dir.path()+"/doc",error;QVERIFY(bp::atomicWrite(path,"disk",&error));
  QList<QList<QUrl> > lists;
  lists<<(QList<QUrl>()<<QUrl("https://example.invalid/file"))
   <<(QList<QUrl>()<<QUrl::fromLocalFile(dir.path()))
   <<(QList<QUrl>()<<QUrl::fromLocalFile(path)<<QUrl::fromLocalFile(path))
   <<(QList<QUrl>()<<QUrl::fromLocalFile(path+QChar(0)+"suffix"));
#ifdef Q_OS_UNIX
  QString fifo=dir.path()+"/fifo";QVERIFY(::mkfifo(QFile::encodeName(fifo).constData(),0600)==0);
  lists<<(QList<QUrl>()<<QUrl::fromLocalFile(fifo));
#endif
  QSignalSpy dropped(w->edit,SIGNAL(fileDropped(QString)));w->edit->setPlainText("untouched");
  foreach(const QList<QUrl> &urls,lists){
   QMimeData mime;mime.setUrls(urls);
   QDragEnterEvent enter(QPoint(1,1),Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);QApplication::sendEvent(w->edit->viewport(),&enter);QVERIFY(!enter.isAccepted());
  }
  QVERIFY(dropped.isEmpty());QCOMPARE(w->edit->toPlainText(),QString("untouched"));
 }
 void hostileRecentCounts(){
  QStringList recent;for(int i=0;i<10000;++i)recent<<QString::number(i);
  w->prefs.setValue("recent",recent);w->recent();
  // Ten entries, one separator, one clear action.
  QCOMPARE(w->recentMenu->actions().size(),12);
  recent=QStringList()<<QString(32769,'x')<<QString("bad")+QChar(0)<<"valid";
  w->prefs.setValue("recent",recent);w->recent();QCOMPARE(w->recentMenu->actions().size(),3);
 }
 void nativePlugin(){
  QDir built(QCoreApplication::applicationDirPath()+"/plugins");QStringList files=built.entryList(QDir::Files);QString source;
  foreach(QString f,files)if(QLibrary::isLibrary(f)&&f.contains("bunnypad_sample"))source=built.absoluteFilePath(f);
  QVERIFY(!source.isEmpty());QString dir=userDir+"/plugins";QDir().mkpath(dir);QString dest=dir+"/"+QFileInfo(source).fileName();QVERIFY(QFile::copy(source,dest));
  w->loadPlugins();QVERIFY(w->plugins.isEmpty());w->prefs.setValue("plugins/enabled",true);w->loadPlugins();QVERIFY(w->plugins.isEmpty());
  bp::trust(w->prefs,dest,bp::hashFile(dest));w->loadPlugins();QCOMPARE(w->plugins.size(),1);w->edit->setPlainText("BunnyPad");QVERIFY(!w->pluginMenu->actions().isEmpty());w->pluginMenu->actions().first()->trigger();QCOMPARE(w->edit->toPlainText(),QString("BUNNYPAD"));
  QFile f(dest);QVERIFY(f.open(QIODevice::ReadOnly));QByteArray changed=f.readAll()+"changed";f.close();QString error;QVERIFY(bp::atomicWrite(dest,changed,&error));QVERIFY(!bp::trusted(w->prefs,dest));
 }
};
QTEST_MAIN(UiTests)
#include "ui_tests.moc"
