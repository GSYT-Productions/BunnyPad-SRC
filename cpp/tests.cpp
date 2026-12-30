// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "core.h"
#include <QtTest>
#include <QSet>
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#ifdef Q_OS_UNIX
#include <sys/stat.h>
#endif
class CoreTests:public QObject{
 Q_OBJECT
private slots:

 void stringKeysComplete(){
  QString dir=BP_CPP_DIR;
  auto keysOf=[](const QString &path){QSet<QString> k;QFile f(path);if(!f.open(QIODevice::ReadOnly))return k;QString t=QString::fromUtf8(f.readAll());QRegularExpression re("<string name=\"([^\"]+)\"");QRegularExpressionMatchIterator i=re.globalMatch(t);while(i.hasNext())k.insert(i.next().captured(1));return k;};
  QSet<QString> base=keysOf(dir+"/res/values/strings.xml");QVERIFY(base.size()>100);
  QStringList missing,legacy;
  foreach(QString k,base)if(k.startsWith("legacy_"))legacy<<k;
  QVERIFY2(legacy.isEmpty(),qPrintable(legacy.join(",")));
  QDir d(dir);QStringList files=d.entryList(QStringList()<<"*.cpp"<<"*.h",QDir::Files);
  QRegularExpression use("trKey\\(\"([a-z0-9_]+)\"\\)|\\bS\\(\"([a-z0-9_]+)\"\\)");
  foreach(QString fn,files){QFile f(dir+"/"+fn);QVERIFY(f.open(QIODevice::ReadOnly));QString t=QString::fromUtf8(f.readAll());QRegularExpressionMatchIterator i=use.globalMatch(t);
   while(i.hasNext()){QRegularExpressionMatch m=i.next();QString k=m.captured(1).isEmpty()?m.captured(2):m.captured(1);if(!base.contains(k))missing<<fn+":"+k;}}
  QVERIFY2(missing.isEmpty(),qPrintable(missing.join(", ")));
  QStringList extra;
  foreach(QString loc,QStringList()<<"de"<<"es"){foreach(QString k,keysOf(dir+"/res/values-"+loc+"/strings.xml"))if(!base.contains(k))extra<<loc+":"+k;}
  QVERIFY2(extra.isEmpty(),qPrintable(extra.join(", ")));
 }
 void exitEggs(){QCOMPARE(bp::exitEggKey(QDate(2026,4,11)),QString("exit_april"));QCOMPARE(bp::exitEggKey(QDate(2026,9,15)),QString("exit_september"));QVERIFY(bp::exitEggKey(QDate(2026,11,28)).isEmpty());}
 void hostileFilesystem(){
  QTemporaryDir dir;QString error,path=dir.path()+"/doc";bp::Document d;
  QVERIFY(bp::atomicWrite(path,"regular",&error));
  QVERIFY(bp::read(path,d,&error));
  QCOMPARE(d.diskFingerprint,bp::hashFile(path));
  QVERIFY(bp::samePath(path,dir.path()+"/./doc"));
#ifdef Q_OS_UNIX
  QString link=dir.path()+"/link";QVERIFY(QFile::link(path,link));
  QVERIFY(bp::samePath(link,path));
  QVERIFY(!bp::read(link,d,&error));QVERIFY(!bp::save(bp::Document(),&error));
  QVERIFY(!bp::atomicWrite(link,"bad",&error));
  QString fifo=dir.path()+"/fifo";QVERIFY(::mkfifo(QFile::encodeName(fifo).constData(),0600)==0);
  QElapsedTimer timer;timer.start();
  QVERIFY(!bp::read(fifo,d,&error));QVERIFY(bp::hashFile(fifo,&error).isEmpty());
  QVERIFY(!bp::atomicWrite(fifo,"bad",&error));QVERIFY(timer.elapsed()<1000);
  QVERIFY(!bp::read("/dev/zero",d,&error));QVERIFY(!bp::atomicWrite("/dev/null","bad",&error));
  QVERIFY(!bp::loadSession(fifo,d,&error));
  QString alias=dir.path()+"/alias";QVERIFY(QFile::link(dir.path(),alias));
  QVERIFY(!bp::atomicWrite(alias+"/doc","bad",&error));
#endif
  QVERIFY(!bp::read(dir.path(),d,&error));QVERIFY(!bp::atomicWrite(dir.path(),"bad",&error));
  QVERIFY(!bp::read(path+QChar(0)+"suffix",d,&error));
  d.path=path;d.text="saved";QString hash;
  QVERIFY(bp::save(d,&error,&hash));QCOMPARE(hash,bp::hashFile(path));
 }
 void sessionParserAtomicity(){
  QList<bp::SessionEntry> out;bp::SessionEntry initial;initial.document.text="unchanged";out<<initial;
  int active=7;QString error;
  const QByteArray bad[]={"[]","{}",R"({"version":2.1,"documents":[],"active":0})",
   R"({"version":1,"path":"bad\u0000path","text":"t","encoding":"utf-8","ending":"\n"})"};
  for(unsigned i=0;i<sizeof(bad)/sizeof(bad[0]);++i){
   QVERIFY(!bp::parseSessions(bad[i],out,active,&error));QCOMPARE(out.size(),1);
   QCOMPARE(out[0].document.text,QString("unchanged"));QCOMPARE(active,7);
  }
 }
 void encodings(){
  QList<QByteArray> a;a<<QByteArray("hello\r\nworld")<<QByteArray("\xef\xbb\xbfhello")<<QByteArray::fromHex("fffe680069000d000a00")<<QByteArray::fromHex("feff00680069000d000a")<<QByteArray::fromHex("636166e9");
  foreach(QByteArray b,a){bp::Document d;QString e;QByteArray out;QVERIFY2(bp::decode(b,d,&e),qPrintable(e));QVERIFY(bp::encode(d,out,&e));QCOMPARE(out,b);}
 }
 void repeatedBom(){
  foreach(QByteArray bytes,QList<QByteArray>()<<QByteArray::fromHex("fffefffefffe61000d0061000d00ff00")<<QByteArray::fromHex("fefffeff0061")<<QByteArray::fromHex("efbbbfefbbbf61")){
   bp::Document d,back;QByteArray encoded;QString error;
   QVERIFY(bp::decode(bytes,d,&error));QVERIFY(d.text.startsWith(QChar(0xfeff)));
   QVERIFY(bp::encode(d,encoded,&error));QCOMPARE(encoded,bytes);
   QVERIFY(bp::decode(encoded,back,&error));QCOMPARE(back.text,d.text);
  }
 }
 void lineEndings(){foreach(QString ending,QStringList()<<"\n"<<"\r"<<"\r\n"){bp::Document d;QString e;QVERIFY(bp::decode(("a"+ending+"b").toUtf8(),d,&e));QCOMPARE(d.ending,ending);QCOMPARE(d.text,QString("a\nb"));}}
 void reject(){bp::Document d;QString e;QVERIFY(!bp::decode(QByteArray(bp::MaxBytes+1,'a'),d,&e));QVERIFY(!bp::decode(QByteArray("a\0b",3),d,&e));QVERIFY(!bp::decode(QByteArray::fromHex("fffe61"),d,&e));d.encoding="latin-1";d.text=QString::fromUtf8("🐇");QByteArray b;QVERIFY(!bp::encode(d,b,&e));}
 void chunkedRoundtrip(){
  QTemporaryDir dir;QString error;
  foreach(QString enc,QStringList()<<"utf-8"<<"utf-8-bom"<<"utf-16-le"<<"utf-16-be"<<"latin-1"){
   foreach(QString ending,QStringList()<<"\n"<<"\r"<<"\r\n"){
    bp::Document d;d.encoding=enc;d.ending=ending;d.path=dir.path()+"/doc";
    d.text=QString(262143,'a')+(enc=="latin-1"?QString::fromUtf8("é"):QString::fromUtf8("🐇"));
    d.text+="\n"+QString(262144,'b')+"\n\n";
    QByteArray expected;
    QString expanded=d.text;expanded.replace("\n",ending);
    if(enc=="utf-8"||enc=="utf-8-bom"){expected=expanded.toUtf8();if(enc=="utf-8-bom")expected.prepend("\xef\xbb\xbf");}
    else {
     QTextCodec::ConverterState state(QTextCodec::IgnoreHeader);
     expected=QTextCodec::codecForName(enc=="latin-1"?"ISO-8859-1":enc=="utf-16-le"?"UTF-16LE":"UTF-16BE")->fromUnicode(expanded.constData(),expanded.size(),&state);
     if(enc=="utf-16-le")expected.prepend("\xff\xfe");
     if(enc=="utf-16-be")expected.prepend("\xfe\xff");
    }
    QByteArray encoded;QVERIFY2(bp::encode(d,encoded,&error),qPrintable(error));QCOMPARE(encoded,expected);
    QVERIFY2(bp::save(d,&error),qPrintable(error));QFile f(d.path);QVERIFY(f.open(QIODevice::ReadOnly));QCOMPARE(f.readAll(),expected);
    bp::Document back;QVERIFY2(bp::read(d.path,back,&error),qPrintable(error));QCOMPARE(back.text,d.text);QCOMPARE(back.encoding,d.encoding);QCOMPARE(back.ending,d.ending);
   }
  }
 }
 void streamFailureKeepsOriginal(){
  QTemporaryDir dir;QString error;bp::Document d;d.path=dir.path()+"/doc";
  QVERIFY(bp::atomicWrite(d.path,"original",&error));
  QList<bp::Document> bad;
  d.encoding="latin-1";d.text=QString(524288,'a')+QString::fromUtf8("🐇");bad<<d;
  d.encoding="utf-8";d.text=QString(524288,'a')+QChar(0);bad<<d;
  d.text=QString(bp::MaxBytes,'a')+"b";bad<<d;
  d.text="a";d.ending="wrong";bad<<d;
  foreach(const bp::Document &x,bad){
   QByteArray bytes("unchanged");QVERIFY(!bp::encode(x,bytes,&error));QCOMPARE(bytes,QByteArray("unchanged"));
   QVERIFY(!bp::save(x,&error));QFile f(x.path);QVERIFY(f.open(QIODevice::ReadOnly));QCOMPARE(f.readAll(),QByteArray("original"));
  }
 }
 void mixedEndingsAndBom(){
  bp::Document d;QString error;QVERIFY(bp::decode("a\r\nb\rc\nd\r",d,&error));QCOMPARE(d.text,QString("a\nb\nc\nd\n"));QCOMPARE(d.ending,QString("\r\n"));
  foreach(QByteArray b,QList<QByteArray>()<<QByteArray::fromHex("efbbbf")<<QByteArray::fromHex("fffe")<<QByteArray::fromHex("feff")){
   QByteArray original=b;QVERIFY(bp::decode(b,d,&error));QCOMPARE(b,original);QByteArray out;QVERIFY(bp::encode(d,out,&error));QCOMPARE(out,b);
  }
 }
 void atomic(){
  QTemporaryDir dir;QString p=dir.path()+"/doc",e;QVERIFY(bp::atomicWrite(p,"old",&e));QVERIFY(bp::atomicWrite(p,"new",&e));QFile f(p);QVERIFY(f.open(QIODevice::ReadOnly));QCOMPARE(f.readAll(),QByteArray("new"));f.close();
  QVERIFY(!bp::atomicWrite(p+"/bad","oops",&e));QVERIFY(f.open(QIODevice::ReadOnly));QCOMPARE(f.readAll(),QByteArray("new"));
 }
 void savePermissions(){
#ifdef Q_OS_UNIX
  QTemporaryDir dir;bp::Document d;QString error;d.path=dir.path()+"/private";d.text="new text";
  QVERIFY(bp::atomicWrite(d.path,"old",&error));
  QVERIFY(QFile::setPermissions(d.path,QFile::ReadOwner|QFile::WriteOwner));
  QVERIFY(bp::save(d,&error));
  QFile::Permissions p=QFile::permissions(d.path);
  QVERIFY(!(p&(QFile::ReadGroup|QFile::WriteGroup|QFile::ReadOther|QFile::WriteOther)));
#endif
 }

 void sessionsRoundTrip(){
  QTemporaryDir dir;QString p=dir.path()+"/sessions",e;QList<bp::SessionEntry> in,out;int active=-1;
  bp::SessionEntry a;a.dirty=true;a.document.text=QString::fromUtf8("one \xf0\x9f\x90\x87\n");a.document.path="/tmp/a.py";a.document.encoding="utf-16-le";a.document.ending="\r\n";
  bp::SessionEntry b;b.dirty=false;b.document.path="/tmp/b.json";
  bp::SessionEntry c;c.dirty=true;c.document.text="third";
  in<<a<<b<<c;
  QVERIFY(bp::saveSessions(p,in,2,&e));QVERIFY(bp::loadSessions(p,out,active,&e));
  QCOMPARE(out.size(),3);QCOMPARE(active,2);
  QCOMPARE(out[0].document.text,a.document.text);QCOMPARE(out[0].document.encoding,QString("utf-16-le"));QCOMPARE(out[0].document.ending,QString("\r\n"));QVERIFY(out[0].dirty);
  QVERIFY(!out[1].dirty);QVERIFY(out[1].document.text.isEmpty());QCOMPARE(out[1].document.path,QString("/tmp/b.json"));
  bp::Document first;QVERIFY(bp::loadSession(p,first,&e));QCOMPARE(first.path,QString("/tmp/a.py"));
  // Version 1 files still load as one dirty document with active index 0.
  bp::Document one;one.text="legacy";one.path="/x";QVERIFY(bp::saveSession(p,one,&e));QVERIFY(bp::loadSessions(p,out,active,&e));
  QCOMPARE(out.size(),1);QCOMPARE(active,0);QVERIFY(out[0].dirty);QCOMPARE(out[0].document.text,QString("legacy"));
 }
 void sessionsRejectBad(){
  QTemporaryDir dir;QString p=dir.path()+"/bad",e;QList<bp::SessionEntry> out,none;int active=0;
  QVERIFY(!bp::saveSessions(p,none,0,&e));
  QList<bp::SessionEntry> many;for(int i=0;i<=bp::MaxSessionDocuments;++i){bp::SessionEntry x;x.dirty=true;x.document.text="x";many<<x;}
  QVERIFY(!bp::saveSessions(p,many,0,&e));
  QList<bp::SessionEntry> big;for(int i=0;i<3;++i){bp::SessionEntry x;x.dirty=true;x.document.text=QString(bp::MaxBytes,'a');big<<x;}
  QVERIFY(!bp::saveSessions(p,big,0,&e));
  struct Case{const char *json;};
  const char *bad[]={"{}","{\"version\":2}","{\"version\":2,\"active\":0,\"documents\":[]}",
   "{\"version\":2,\"active\":0,\"documents\":[{\"path\":\"\",\"dirty\":false,\"text\":\"\",\"encoding\":\"utf-8\",\"ending\":\"\\n\"}]}",
   "{\"version\":2,\"active\":0,\"documents\":[{\"path\":\"a\",\"dirty\":false,\"text\":\"leak\",\"encoding\":\"utf-8\",\"ending\":\"\\n\"}]}",
   "{\"version\":2,\"active\":0,\"documents\":[{\"path\":\"a\",\"dirty\":true,\"text\":\"t\",\"encoding\":\"ebcdic\",\"ending\":\"\\n\"}]}",
   "{\"version\":2,\"active\":0,\"documents\":[{\"path\":\"a\",\"dirty\":true,\"text\":\"t\",\"encoding\":\"utf-8\",\"ending\":\"x\"}]}",
   "{\"version\":2,\"active\":0,\"documents\":[{\"path\":\"a\",\"dirty\":\"yes\",\"text\":\"t\",\"encoding\":\"utf-8\",\"ending\":\"\\n\"}]}","not json"};
  for(unsigned i=0;i<sizeof(bad)/sizeof(bad[0]);++i){QString err;QVERIFY(bp::atomicWrite(p,bad[i],&err));QVERIFY2(!bp::loadSessions(p,out,active,&e),bad[i]);}
  // An out of range active index is clamped to the first document.
  QVERIFY(bp::atomicWrite(p,"{\"version\":2,\"active\":9,\"documents\":[{\"path\":\"a\",\"dirty\":true,\"text\":\"t\",\"encoding\":\"utf-8\",\"ending\":\"\\n\"}]}",&e));
  QVERIFY(bp::loadSessions(p,out,active,&e));QCOMPARE(active,0);
 }
 void recovery(){QTemporaryDir dir;bp::Document d,r;d.text=QString::fromUtf8("hello 🐇\n\n");d.path="/nonexistent";QString e,p=dir.path()+"/session";QVERIFY(bp::saveSession(p,d,&e));QVERIFY(bp::loadSession(p,r,&e));QCOMPARE(r.text,d.text);QCOMPARE(r.path,d.path);}
 void recoveryBeforeChangingEncoding(){
  QTemporaryDir dir;bp::Document d,back;QString error,path=dir.path()+"/session";
  d.text=QString::fromUtf8("emoji 🐇");d.encoding="latin-1";
  QVERIFY(bp::saveSession(path,d,&error));QVERIFY(bp::loadSession(path,back,&error));
  QCOMPARE(back.text,d.text);QCOMPARE(back.encoding,d.encoding);
 }
 void translations(){
  QTemporaryDir dir;QDir().mkpath(dir.path()+"/values");QDir().mkpath(dir.path()+"/values-de");QString e;
  QVERIFY(bp::atomicWrite(dir.path()+"/values/strings.xml","<resources><string name=\"file\">File</string><string name=\"save\">Save</string></resources>",&e));
  QVERIFY(bp::atomicWrite(dir.path()+"/values-de/strings.xml","<resources><string name=\"file\">Datei</string><string name=\"save\"></string></resources>",&e));
  bp::Strings s;QVERIFY(s.load(dir.path(),"de_DE",&e));QCOMPARE(s.get("file"),QString("Datei"));QCOMPARE(s.get("save"),QString("Save"));QCOMPARE(s.get("unknown"),QString("unknown"));
 }
 void pins(){QTemporaryDir d;QString p=d.path()+"/plugin",e;QSettings s(d.path()+"/trust.ini",QSettings::IniFormat);QVERIFY(bp::atomicWrite(p,"one",&e));QVERIFY(!bp::trusted(s,p));bp::trust(s,p,bp::hashFile(p));QVERIFY(bp::trusted(s,p));QVERIFY(bp::atomicWrite(p,"two",&e));QVERIFY(!bp::trusted(s,p));}
 void stylesheets(){QString e;QVERIFY(bp::validateQss("QWidget { color: red; background: qlineargradient(x1:0, stop:0 red); }",&e));QVERIFY(bp::validateQss("/* only comment */",&e));QVERIFY(!bp::validateQss("QWidget {",&e));QVERIFY(!bp::validateQss("QWidget { nonsense }",&e));QVERIFY(!bp::validateQss("QWidget { color: red; } trailing",&e));QVERIFY(!bp::validateQss("/* never closed",&e));}
 void translationLimits(){
  QTemporaryDir dir;QDir().mkpath(dir.path()+"/values");QString p=dir.path()+"/values/strings.xml",error;
  QList<QByteArray> bad;
  bad<<QByteArray("<!DOCTYPE resources [<!ENTITY x 'expanded'>]><resources><string name='x'>&x;</string></resources>")
   <<QByteArray("<!DOCTYPE resources SYSTEM 'file:///etc/passwd'><resources/>")
   <<QByteArray("<resources><string name='x'><nested/></string></resources>")
   <<QByteArray("<resources><unknown/></resources>")
   <<QByteArray("<wrong/>")
   <<QByteArray(1024*1024+1,'x')
   <<QByteArray("<resources><string name='x'>")+QByteArray(16385,'x')+"</string></resources>";
  foreach(QByteArray bytes,bad){QVERIFY(bp::atomicWrite(p,bytes,&error));bp::Strings strings;QVERIFY2(!strings.load(dir.path(),"en",&error),bytes.left(100).constData());}
 }
 void privateRecovery(){
  QTemporaryDir dir;bp::Document d;d.text="private";QString p=dir.path()+"/session",error;
  QVERIFY(bp::atomicWrite(p,"old",&error));QVERIFY(QFile::setPermissions(p,QFile::ReadOwner|QFile::WriteOwner|QFile::ReadGroup|QFile::ReadOther));
  QVERIFY(bp::saveSession(p,d,&error));
#ifdef Q_OS_UNIX
  QFile::Permissions bits=QFileInfo(p).permissions();
  QVERIFY(!(bits&(QFile::ReadGroup|QFile::WriteGroup|QFile::ExeGroup|QFile::ReadOther|QFile::WriteOther|QFile::ExeOther)));
#endif
 }
 void pluginPaths(){
  QTemporaryDir dir;QString error,root=dir.path()+"/plugins";QVERIFY(QDir().mkpath(root));QString p=root+"/module.so";
  QVERIFY(bp::atomicWrite(p,"binary",&error));QVERIFY(bp::pluginPathAllowed(p,root));
  QVERIFY(!bp::pluginPathAllowed("module.so",root));QVERIFY(!bp::pluginPathAllowed(p,dir.path()));
#ifdef Q_OS_UNIX
  QString link=dir.path()+"/alias";QVERIFY(QFile::link(root,link));
  QVERIFY(!bp::pluginPathAllowed(link+"/module.so",link));
  QString outside=dir.path()+"/outside";QVERIFY(bp::atomicWrite(outside,"binary",&error));
  QVERIFY(QFile::link(outside,root+"/escape.so"));QVERIFY(!bp::pluginPathAllowed(root+"/escape.so",root));
#endif
  QJsonObject meta;meta["IID"]="invalid";QVERIFY(!bp::pluginManifestValid(meta));
  meta["padding"]=QString(16385,'x');QVERIFY(!bp::pluginManifestValid(meta));
 }
 void boundedFuzz(){
  QTemporaryDir dir;QDir().mkpath(dir.path()+"/values");QString p=dir.path()+"/values/strings.xml",error;
  quint32 state=0x42b00;
  for(int trial=0;trial<512;++trial){
   QByteArray b;int n=trial%257;
   for(int j=0;j<n;++j){state=state*1664525u+1013904223u;b.append(char(state>>24));}
   if(trial%3==0)b.prepend(QByteArray::fromHex("fffe"));
   bp::Document d;
   if(bp::decode(b,d,&error)){QByteArray encoded;if(bp::encode(d,encoded,&error)){bp::Document back;QVERIFY(bp::decode(encoded,back,&error));QCOMPARE(back.text,d.text);}}
   QByteArray xml=trial%2?b:QByteArray("<resources><string name='x'>")+b+"</string></resources>";
   QVERIFY(bp::atomicWrite(p,xml,&error));bp::Strings strings;strings.load(dir.path(),"en",&error);
   bp::scanBinary(b);
  }
 }
 void assetBoundaries(){
  QTemporaryDir dir;QString path=dir.path()+"/asset";QByteArray out="unchanged";
  QFile f(path);QVERIFY(f.open(QIODevice::WriteOnly));f.write("12345");f.close();
  QVERIFY(!bp::readAsset(path,4,out));QCOMPARE(out,QByteArray("unchanged"));
  QVERIFY(bp::readAsset(path,5,out));QCOMPARE(out,QByteArray("12345"));
  QVERIFY(!bp::readAsset(dir.path(),5,out));
#ifdef Q_OS_UNIX
  QString fifo=dir.path()+"/pipe";QVERIFY(::mkfifo(QFile::encodeName(fifo).constData(),0600)==0);
  QElapsedTimer elapsed;elapsed.start();QVERIFY(!bp::readAsset(fifo,1024,out));
  QMap<QString,QString> strings;bp::Strings loader;QVERIFY(!loader.load(fifo,"en"));
  QVERIFY(elapsed.elapsed()<500);
  QString link=dir.path()+"/link";QVERIFY(QFile::link(path,link));QVERIFY(!bp::readAsset(link,5,out));
#endif
 }
 void scannerAggregateBudget(){
  // A compact PE can reuse a thunk table in thousands of import descriptors.
  QByteArray b(100000,0);b.replace(0,2,"MZ");
  auto n=[&](int off,quint32 v,int size){for(int i=0;i<size;++i)b[off+i]=char(v>>(i*8));};
  n(0x3c,0x80,4);n(0x80,0x4550,4);n(0x86,1,2);n(0x94,224,2);
  n(0x98,0x10b,2);n(0x98+60,b.size(),4);n(0x98+104,512,4);n(0x98+108,40020,4);
  for(int i=0;i<2000;++i){n(512+i*20,50000,4);n(512+i*20+12,60000,4);n(512+i*20+16,50000,4);}
  for(int i=0;i<1000;++i)n(50000+i*4,61000,4);
  b.replace(60000,11,QByteArray("ws2_32.dll",11));
  b.replace(61002,15,QByteArray("CreateProcessA",15));
  QElapsedTimer clock;clock.start();bp::Scan scan=bp::scanBinary(b);
  QVERIFY(!scan.valid);QVERIFY(scan.flags.size()<10);QVERIFY(clock.elapsed()<2000);
  QVERIFY(scan.flags.join(" ").contains("incomplete"));
 }
 void scannerElfOverflow(){
  QByteArray b(512,0);b.replace(0,4,QByteArray("\x7f""ELF",4));b[4]=2;b[5]=1;
  auto n=[&](int off,quint64 v,int size){for(int i=0;i<size;++i)b[off+i]=char(v>>(i*8));};
  n(40,64,8);n(58,64,2);n(60,3,2);
  n(128+4,11,4);n(128+24,Q_UINT64_C(0xfffffffffffffff0),8);n(128+32,48,8);
  n(128+40,2,4);n(128+56,24,8);n(192+24,320,8);n(192+32,64,8);
  QVERIFY(!bp::scanBinary(b).valid);
 }
 void scannerInvalid(){QVERIFY(!bp::scanBinary("MZbad").valid);QVERIFY(!bp::scanBinary("unknown").valid);for(int i=0;i<128;++i)bp::scanBinary(QByteArray(i,'\xff'));}
 void scannerPe(){
  QByteArray b(1024,0);b.replace(0,2,"MZ");
  auto n=[&](int off,quint32 v,int size){for(int i=0;i<size;++i)b[off+i]=char(v>>(i*8));};
  n(0x3c,0x80,4);n(0x80,0x4550,4);n(0x86,1,2);n(0x94,224,2);int opt=0x98;
  n(opt,0x10b,2);n(opt+60,1024,4);n(opt+104,512,4);n(opt+108,40,4);
  n(512,600,4);n(524,700,4);n(528,600,4);n(600,750,4);
  b.replace(700,11,QByteArray("ws2_32.dll",11));b.replace(752,16,QByteArray("CreateProcessA\0",15));
  bp::Scan s=bp::scanBinary(b);QVERIFY(s.valid);QVERIFY(s.flags.join(" ").contains("Network"));QVERIFY(s.flags.join(" ").contains("Process"));
 }
 void scannerElf(){
  QByteArray b(512,0);b.replace(0,4,QByteArray("\x7f""ELF",4));b[4]=2;b[5]=1;
  auto n=[&](int off,quint64 v,int size){for(int i=0;i<size;++i)b[off+i]=char(v>>(i*8));};
  n(40,64,8);n(58,64,2);n(60,3,2);
  n(128+4,11,4);n(128+24,256,8);n(128+32,48,8);n(128+40,2,4);n(128+56,24,8);
  n(192+24,320,8);n(192+32,64,8);n(280,1,4);b.replace(321,7,QByteArray("dlopen",7));
  bp::Scan s=bp::scanBinary(b);QVERIFY(s.valid);QVERIFY(s.flags.join(" ").contains("Dynamic"));
 }
};
QTEST_GUILESS_MAIN(CoreTests)
#include "tests.moc"
