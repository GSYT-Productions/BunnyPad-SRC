// SPDX-License-Identifier: Apache-2.0
#include "window.h"
#include <QtTest>
class UiTests:public QObject{
 Q_OBJECT
 QTemporaryDir settings;
 Window *w;
 QString userDir;
private slots:
 void initTestCase(){
  QCoreApplication::setOrganizationName("BunnyPadTests");QCoreApplication::setApplicationName("BunnyPad_"+QUuid::createUuid().toString().remove('{').remove('}'));
  QSettings::setDefaultFormat(QSettings::IniFormat);QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,settings.path());
  QStandardPaths::setTestModeEnabled(true);userDir=QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
 }
 void init(){QSettings s;s.clear();QFile::remove(userDir+"/recovery.json");w=new Window;}
 void cleanup(){w->recoveryTimer.stop();delete w;QDir(userDir).removeRecursively();}
 void cleanupTestCase(){QDir(userDir).removeRecursively();}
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
 void openSaveRecovery(){
  QTemporaryDir dir;QString path=dir.path()+"/doc",error;QByteArray bytes=QByteArray::fromHex("fffe61000d000a006200");
  QVERIFY(bp::atomicWrite(path,bytes,&error));QVERIFY(w->open(path));QVERIFY(w->doc.text.isEmpty());QCOMPARE(w->doc.encoding,QString("utf-16-le"));QVERIFY(w->save());QFile f(path);QVERIFY(f.open(QIODevice::ReadOnly));QCOMPARE(f.readAll(),bytes);
  w->edit->insertPlainText("x");w->snapshot();QVERIFY(w->doc.text.isEmpty());bp::Document recovered;QVERIFY(bp::loadSession(w->recoveryPath,recovered,&error));QCOMPARE(recovered.text,w->edit->toPlainText());QCOMPARE(recovered.path,path);
  QVERIFY(w->save());QVERIFY(!QFileInfo(w->recoveryPath).exists());QVERIFY(w->prefs.value("recent").toStringList().contains(path));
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
 void pluginDirectoryIsolation(){
#ifdef Q_OS_UNIX
  QTemporaryDir elsewhere;QString dir=userDir+"/plugins";QDir(dir).removeRecursively();
  QVERIFY(QFile::link(elsewhere.path(),dir));
  QDir built(QCoreApplication::applicationDirPath()+"/plugins");QStringList files=built.entryList(QDir::Files);QString source;
  foreach(QString f,files)if(QLibrary::isLibrary(f))source=built.absoluteFilePath(f);
  QVERIFY(!source.isEmpty());QString dest=dir+"/"+QFileInfo(source).fileName();QVERIFY(QFile::copy(source,dest));
  bp::trust(w->prefs,dest,bp::hashFile(dest));QVERIFY(!w->enablePlugin(dest,false));QVERIFY(w->plugins.isEmpty());QVERIFY(QFile::remove(dir));
#endif
 }
 void nativePlugin(){
  QDir built(QCoreApplication::applicationDirPath()+"/plugins");QStringList files=built.entryList(QDir::Files);QString source;
  foreach(QString f,files)if(QLibrary::isLibrary(f))source=built.absoluteFilePath(f);
  QVERIFY(!source.isEmpty());QString dir=userDir+"/plugins";QDir().mkpath(dir);QString dest=dir+"/"+QFileInfo(source).fileName();QVERIFY(QFile::copy(source,dest));
  w->loadPlugins();QVERIFY(w->plugins.isEmpty());w->prefs.setValue("plugins/enabled",true);w->loadPlugins();QVERIFY(w->plugins.isEmpty());
  bp::trust(w->prefs,dest,bp::hashFile(dest));w->loadPlugins();QCOMPARE(w->plugins.size(),1);w->edit->setPlainText("BunnyPad");QVERIFY(!w->pluginMenu->actions().isEmpty());w->pluginMenu->actions().first()->trigger();QCOMPARE(w->edit->toPlainText(),QString("BUNNYPAD"));
  QFile f(dest);QVERIFY(f.open(QIODevice::ReadOnly));QByteArray changed=f.readAll()+"changed";f.close();QString error;QVERIFY(bp::atomicWrite(dest,changed,&error));QVERIFY(!bp::trusted(w->prefs,dest));
 }
};
QTEST_MAIN(UiTests)
#include "ui_tests.moc"
