// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "core.h"
#include <functional>
#include <cerrno>
#ifdef Q_OS_UNIX
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#elif defined(Q_OS_WIN)
#include <io.h>
#include "windowsfiles.h"
#endif
namespace bp {
static bool fail(QString *e,const QString &s){if(e)*e=s;return false;}
bool decode(const QByteArray &bytes,Document &out,QString *e){
 if(bytes.size()>MaxBytes)return fail(e,"This file exceeds the 16 MiB limit.");
 Document d;QByteArray codec="UTF-8";int offset=0;bool bom=false;
 const QByteArray &b=bytes;
 if(b.startsWith("\xef\xbb\xbf")){d.encoding="utf-8-bom";offset=3;bom=true;}
 else if(b.startsWith("\xff\xfe")){d.encoding="utf-16-le";codec="UTF-16LE";offset=2;bom=true;}
 else if(b.startsWith("\xfe\xff")){d.encoding="utf-16-be";codec="UTF-16BE";offset=2;bom=true;}
 // The outer BOM was already consumed. Preserve a leading U+FEFF in content.
 QTextCodec::ConverterState state(QTextCodec::IgnoreHeader);
 d.text=QTextCodec::codecForName(codec)->toUnicode(b.constData()+offset,b.size()-offset,&state);
 if(state.invalidChars||state.remainingChars){
  if(bom)return fail(e,"Invalid encoded text.");
  d.encoding="latin-1";d.text=QString::fromLatin1(b);
 }
 if(d.text.contains(QChar(0)))return fail(e,"Binary NUL characters are not supported.");
 d.ending=d.text.contains("\r\n")?"\r\n":d.text.contains('\r')?"\r":"\n";
 // Compact CRLF/CR in the decoder's unique buffer, without replace() temporaries.
 if(d.text.contains('\r')){
  QChar *data=d.text.data();int written=0;
  for(int i=0;i<d.text.size();++i){
   if(data[i]=='\r'){data[written++]='\n';if(i+1<d.text.size()&&data[i+1]=='\n')++i;}
   else data[written++]=data[i];
  }
  d.text.resize(written);
 }
 out=d;return true;
}
// Bound conversion scratch space regardless of document size. A stateful codec
// preserves surrogate pairs at chunk boundaries and reports lossy conversions.
static bool encodeTo(const Document &d,const std::function<bool(const QByteArray &)> &write,QString *e){
 if(d.text.size()>MaxBytes)return fail(e,"This document exceeds the character limit.");
 if(d.ending!="\n"&&d.ending!="\r\n"&&d.ending!="\r")return fail(e,"Invalid line ending.");
 const char *codec=d.encoding=="utf-8"||d.encoding=="utf-8-bom"?"UTF-8":
  d.encoding=="utf-16-le"?"UTF-16LE":d.encoding=="utf-16-be"?"UTF-16BE":d.encoding=="latin-1"?"ISO-8859-1":0;
 if(!codec)return fail(e,"Unsupported encoding.");
 QTextCodec *converter=QTextCodec::codecForName(codec);
 QTextCodec::ConverterState state(QTextCodec::IgnoreHeader);
 qint64 total=0;
 auto emitBytes=[&](const QByteArray &b){
  total+=b.size();if(total>MaxBytes)return fail(e,"This document exceeds the 16 MiB limit.");
  return write(b);
 };
 if(d.encoding=="utf-8-bom"&&!emitBytes(QByteArray("\xef\xbb\xbf",3)))return false;
 if(d.encoding=="utf-16-le"&&!emitBytes(QByteArray("\xff\xfe",2)))return false;
 if(d.encoding=="utf-16-be"&&!emitBytes(QByteArray("\xfe\xff",2)))return false;
 const int chunk=262144;
 for(int at=0;at<d.text.size();){
  int count=qMin(chunk,int(d.text.size()-at));
  // Keep pairs together, including codecs that do not buffer a high surrogate.
  if(at+count<d.text.size()&&d.text.at(at+count-1).isHighSurrogate())--count;
  const QChar *input=d.text.constData()+at;at+=count;
  for(int i=0;i<count;++i)if(input[i].isNull())return fail(e,"Binary NUL characters are not supported.");
  // LF needs no copied QString. Other endings expand in one linear pass,
  // never repeated QString replacement/memmove for each newline.
  QString converted;
  if(d.ending!="\n"){
   converted.resize(count*(d.ending=="\r\n"?2:1));
   QChar *out=converted.data();int used=0;
   for(int i=0;i<count;++i){
    if(input[i]=='\n'){out[used++]='\r';if(d.ending=="\r\n")out[used++]='\n';}
    else out[used++]=input[i];
   }
   converted.resize(used);input=converted.constData();count=used;
  }
  QByteArray b=converter->fromUnicode(input,count,&state);
  if(state.invalidChars)return fail(e,"Encoding cannot represent the document. Choose UTF-8.");
  if(!emitBytes(b))return false;
 }
 if(state.remainingChars)return fail(e,"Incomplete Unicode character.");
 return true;
}
bool encode(const Document &d,QByteArray &out,QString *e){
 QByteArray b;
 if(!encodeTo(d,[&](const QByteArray &chunk){b.append(chunk);return true;},e))return false;
 out=b;return true;
}
static bool validPath(const QString &path){
 if(path.isEmpty()||path.size()>32768||path.contains(QChar(0)))return false;
#ifdef Q_OS_WIN
 QString p=QDir::toNativeSeparators(path);
 if(p.startsWith("\\\\.\\")||p.startsWith("\\\\?\\"))return false;
 // Reject alternate data streams and DOS device names before any QFile open.
 if(p.mid(2).contains(':'))return false;
 foreach(QString part,p.split('\\')){
  QString name=part.section('.',0,0).toUpper();
  if(name=="CON"||name=="PRN"||name=="AUX"||name=="NUL"||
     QRegularExpression("^(COM|LPT)[0-9]$").match(name).hasMatch())return false;
 }
#endif
 return true;
}
QString pathIdentity(const QString &path){
 if(!validPath(path))return QString();
 QFileInfo info(path);QString p=info.canonicalFilePath();
 if(p.isEmpty()){QString parent=QFileInfo(info.absolutePath()).canonicalFilePath();p=parent.isEmpty()?info.absoluteFilePath():parent+"/"+info.fileName();}
 p=QDir::cleanPath(p);
#ifdef Q_OS_WIN
 p=p.toCaseFolded();
#endif
 return p;
}
bool samePath(const QString &a,const QString &b){
 QString x=pathIdentity(a),y=pathIdentity(b);
 if(x.isEmpty()||y.isEmpty())return false;
 if(x==y)return true;
#ifdef Q_OS_UNIX
 struct stat left,right;
 if(::stat(QFile::encodeName(x).constData(),&left)==0&&::stat(QFile::encodeName(y).constData(),&right)==0)
  return S_ISREG(left.st_mode)&&S_ISREG(right.st_mode)&&left.st_dev==right.st_dev&&left.st_ino==right.st_ino;
#endif
 return false;
}
bool writablePath(const QString &path,QString *e){
 if(!validPath(path))return fail(e,"Invalid file path.");
 QFileInfo info(path);
 if(info.isSymLink()||(info.exists()&&!info.isFile()))return fail(e,"Refusing non-regular output. Use Save As.");
 // Resolve ancestor links before presenting a path to the user. Writes reject
 // unexpected alias ancestors rather than following a changed parent link.
 QString parent=QFileInfo(info.absolutePath()).canonicalFilePath();
 if(parent.isEmpty())return fail(e,"Output directory does not exist.");
#ifdef Q_OS_WIN
 const Qt::CaseSensitivity cs=Qt::CaseInsensitive;
#else
 const Qt::CaseSensitivity cs=Qt::CaseSensitive;
#endif
 if(parent.compare(QDir::cleanPath(info.absolutePath()),cs)!=0)return fail(e,"Output directory contains a symbolic link. Use its canonical path.");
 return true;
}
static bool openRegular(QFile &f,const QString &path,QString *e){
 if(!validPath(path))return fail(e,"Invalid file path.");
 QFileInfo info(path);
 if(info.isSymLink()||!info.isFile())return fail(e,"Refusing non-regular input.");
 if(!writablePath(path,e))return false;
#ifdef Q_OS_UNIX
 int fd=::open(QFile::encodeName(path).constData(),O_RDONLY|O_NONBLOCK|O_NOFOLLOW);
 if(fd<0)return fail(e,"Cannot open regular file.");
 struct stat st;
 if(::fstat(fd,&st)!=0||!S_ISREG(st.st_mode)){::close(fd);return fail(e,"Refusing non-regular input.");}
 if(!f.open(fd,QIODevice::ReadOnly,QFileDevice::AutoCloseHandle)){::close(fd);return fail(e,f.errorString());}
#else
 f.setFileName(path);
 if(!f.open(QIODevice::ReadOnly))return fail(e,f.errorString());
#endif
 return true;
}
bool readAsset(const QString &path,qint64 limit,QByteArray &out,QString *e){
 if(limit<0||limit>128*1024*1024)return fail(e,"Invalid asset size limit.");
 QFile f;
 if(path.startsWith(":/")){
  f.setFileName(path);if(!f.open(QIODevice::ReadOnly))return fail(e,f.errorString());
 }else if(!openRegular(f,path,e))return false;
 QByteArray bytes=f.read(limit+1);
 if(f.error()!=QFile::NoError)return fail(e,f.errorString());
 if(bytes.size()>limit)return fail(e,"Asset exceeds its size limit.");
 out=bytes;return true;
}
bool read(const QString &path,Document &d,QString *e){
 QFile f;if(!openRegular(f,path,e))return false;
 QByteArray bytes=f.read(MaxBytes+1);
 if(f.error()!=QFile::NoError)return fail(e,f.errorString());
 Document x;if(!decode(bytes,x,e))return false;
 x.path=pathIdentity(path);
 x.diskFingerprint=QString::fromLatin1(QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex());
 d=x;return true;
}
static bool commitSynced(QSaveFile &f,const QString &path,QString *e){
 if(!f.flush())return fail(e,f.errorString());
#ifdef Q_OS_UNIX
 int result;do{result=::fsync(f.handle());}while(result<0&&errno==EINTR);
 if(result<0)return fail(e,"Cannot sync temporary file.");
#elif defined(Q_OS_WIN)
 if(::_commit(f.handle())!=0)return fail(e,"Cannot sync temporary file.");
#endif
 if(!writablePath(path,e)){f.cancelWriting();return false;}
 if(!f.commit())return fail(e,f.errorString());
#ifdef Q_OS_UNIX
 QByteArray dir=QFile::encodeName(QFileInfo(path).absolutePath());
 int fd=::open(dir.constData(),O_RDONLY|O_DIRECTORY);
 if(fd<0)return fail(e,"File replaced, but cannot open parent directory for sync.");
 do{result=::fsync(fd);}while(result<0&&errno==EINTR);
 ::close(fd);
 if(result<0)return fail(e,"File replaced, but cannot sync parent directory.");
#else
 Q_UNUSED(path);
#endif
 return true;
}
bool atomicWrite(const QString &path,const QByteArray &b,QString *e){
 // QSaveFile uses a sibling temporary file and atomic replacement, without direct-write fallback.
 if(!writablePath(path,e))return false;
 QSaveFile f(path);f.setDirectWriteFallback(false);
 if(!f.open(QIODevice::WriteOnly))return fail(e,f.errorString());
 if(f.write(b)!=b.size())return fail(e,f.errorString());
 return commitSynced(f,path,e);
}
bool save(const Document &d,QString *e,QString *fingerprint){
 if(!writablePath(d.path,e))return false;
 QCryptographicHash hash(QCryptographicHash::Sha256);
 QSaveFile f(d.path);f.setDirectWriteFallback(false);
 if(!f.open(QIODevice::WriteOnly))return fail(e,f.errorString());
 if(!encodeTo(d,[&](const QByteArray &chunk){
  if(f.write(chunk)!=chunk.size())return fail(e,f.errorString());
  hash.addData(chunk);return true;
 },e))return false;
 if(!commitSynced(f,d.path,e))return false;
 if(fingerprint)*fingerprint=QString::fromLatin1(hash.result().toHex());
 return true;
}
static bool writeSessionBytes(const QString &path,const QByteArray &bytes,QString *e){
 if(!writablePath(path,e))return false;
#ifdef Q_OS_WIN
 QString native=QDir::toNativeSeparators(QFileInfo(path).absoluteFilePath());
 QString temp=native+"."+QUuid::createUuid().toString().remove('{').remove('}')+".tmp";
 if(!writePrivateWindowsFile(reinterpret_cast<const wchar_t*>(native.utf16()),
    reinterpret_cast<const wchar_t*>(temp.utf16()),bytes.constData(),DWORD(bytes.size())))
  return fail(e,"Cannot write private recovery file.");
 return true;
#else
 QSaveFile f(path);f.setDirectWriteFallback(false);
 if(!f.open(QIODevice::WriteOnly))return fail(e,f.errorString());
 if(!f.setPermissions(QFile::ReadOwner|QFile::WriteOwner))return fail(e,"Cannot make recovery private.");
 if(f.write(bytes)!=bytes.size())return fail(e,f.errorString());
 return commitSynced(f,path,e);
#endif
}
bool saveSession(const QString &path,const Document &d,QString *e){
 if(d.text.size()>MaxBytes)return fail(e,"Recovery text exceeds the character limit.");
 QJsonObject o;o["version"]=1;o["path"]=d.path;o["text"]=d.text;o["encoding"]=d.encoding;o["ending"]=d.ending;
 return writeSessionBytes(path,QJsonDocument(o).toJson(QJsonDocument::Compact),e);
}
bool saveSessions(const QString &path,const QList<SessionEntry> &entries,int active,QString *e){
 if(entries.isEmpty()||entries.size()>MaxSessionDocuments)return fail(e,"Invalid recovery document count.");
 qint64 total=0;QJsonArray docs;
 foreach(const SessionEntry &entry,entries){
  const Document &d=entry.document;
  if(entry.dirty){total+=d.text.size();if(d.text.size()>MaxBytes||total>MaxSessionChars)return fail(e,"Recovery text exceeds the character limit.");}
  QJsonObject o;o["path"]=d.path;o["dirty"]=entry.dirty;o["text"]=entry.dirty?d.text:QString();o["encoding"]=d.encoding;o["ending"]=d.ending;docs.append(o);
 }
 QJsonObject root;root["version"]=2;root["active"]=qBound(0,active,entries.size()-1);root["documents"]=docs;
 return writeSessionBytes(path,QJsonDocument(root).toJson(QJsonDocument::Compact),e);
}
static bool validSessionDocument(const Document &x,QString *e){
 if(x.path.size()>32768||x.path.contains(QChar(0)))return fail(e,"Invalid recovery path.");
 if(x.text.size()>MaxBytes)return fail(e,"Recovery text exceeds the character limit.");
 if(x.encoding!="utf-8"&&x.encoding!="utf-8-bom"&&x.encoding!="utf-16-le"&&x.encoding!="utf-16-be"&&x.encoding!="latin-1")
  return fail(e,"Invalid recovery encoding.");
 if(x.ending!="\n"&&x.ending!="\r"&&x.ending!="\r\n")return fail(e,"Invalid recovery line ending.");
 // Unsaved edits can legitimately be unrepresentable in the selected encoding.
 return true;
}
bool loadSessions(const QString &path,QList<SessionEntry> &out,int &active,QString *e){
 QFile f;if(!openRegular(f,path,e))return false;
 QByteArray b=f.read(MaxBytes*16+1);
 if(f.error()!=QFile::NoError)return fail(e,f.errorString());
 return parseSessions(b,out,active,e);
}
bool parseSessions(const QByteArray &b,QList<SessionEntry> &out,int &active,QString *e){
 if(b.size()>MaxBytes*16)return fail(e,"Recovery file too large.");
 QJsonParseError pe;QJsonObject o=QJsonDocument::fromJson(b,&pe).object();
 if(pe.error)return fail(e,"Invalid recovery file.");
 QList<SessionEntry> list;
 if(o["version"]==QJsonValue(1)){
  if(!o["text"].isString()||!o["path"].isString())return fail(e,"Invalid recovery file.");
  SessionEntry x;x.dirty=true;x.document.text=o["text"].toString();x.document.path=o["path"].toString();x.document.encoding=o["encoding"].toString();x.document.ending=o["ending"].toString();
  if(!validSessionDocument(x.document,e))return false;
  list.append(x);out=list;active=0;return true;
 }
 if(o["version"]!=QJsonValue(2)||!o["documents"].isArray()||!o["active"].isDouble())return fail(e,"Invalid recovery file.");
 QJsonArray docs=o["documents"].toArray();
 if(docs.isEmpty()||docs.size()>MaxSessionDocuments)return fail(e,"Invalid recovery document count.");
 qint64 total=0;
 for(int i=0;i<docs.size();++i){
  QJsonObject d=docs.at(i).toObject();
  if(!d["text"].isString()||!d["path"].isString()||!d["dirty"].isBool())return fail(e,"Invalid recovery file.");
  SessionEntry x;x.dirty=d["dirty"].toBool();x.document.text=d["text"].toString();x.document.path=d["path"].toString();
  x.document.encoding=d["encoding"].toString();x.document.ending=d["ending"].toString();
  if(!x.dirty&&(!x.document.text.isEmpty()||x.document.path.isEmpty()))return fail(e,"Invalid recovery file.");
  total+=x.document.text.size();if(total>MaxSessionChars)return fail(e,"Recovery text exceeds the character limit.");
  if(!validSessionDocument(x.document,e))return false;
  list.append(x);
 }
 double selected=o["active"].toDouble();
 int a=0;if(selected>=0&&selected<list.size()&&selected==int(selected))a=int(selected);
 out=list;active=a;return true;
}
bool loadSession(const QString &path,Document &d,QString *e){
 QList<SessionEntry> list;int active=0;
 if(!loadSessions(path,list,active,e))return false;
 d=list.first().document;return true;
}
bool Strings::parse(const QString &path,QMap<QString,QString> &out,QString *e){
 QByteArray bytes;if(!readAsset(path,1024*1024,bytes,e))return false;
 return parseTranslation(bytes,out,e);
}
bool parseTranslation(const QByteArray &bytes,QMap<QString,QString> &out,QString *e){
 if(bytes.size()>1024*1024)return fail(e,"Translation file exceeds 1 MiB.");
 QXmlStreamReader r(bytes);QMap<QString,QString> tmp;int count=0;
 // DTDs and entity declarations are rejected before parsing any element text.
 // QXmlStreamReader does not fetch external entities; no resolver is installed.
 int depth=0;bool rootSeen=false;
 while(!r.atEnd()){
  QXmlStreamReader::TokenType token=r.readNext();
  if(token==QXmlStreamReader::DTD||token==QXmlStreamReader::EntityReference)
   return fail(e,"DTD and entities are not allowed in translations.");
  if(token==QXmlStreamReader::StartElement){
   if(++depth>2)return fail(e,"Nested translation elements are not allowed.");
   if(!rootSeen){rootSeen=true;if(r.name()!=QLatin1String("resources"))return fail(e,"Invalid translation root.");continue;}
   if(r.name()!=QLatin1String("string"))return fail(e,"Unknown translation element.");
   QString key=r.attributes().value("name").toString(),value;
   if(key.isEmpty()||key.size()>128||++count>4096)return fail(e,"Invalid translation key or count.");
   // Read manually so DTD/entity tokens cannot hide inside readElementText().
   while(!r.atEnd()){
    token=r.readNext();
    if(token==QXmlStreamReader::EndElement){--depth;break;}
    if(token==QXmlStreamReader::Characters)value+=r.text();
    else if(token!=QXmlStreamReader::Comment)return fail(e,"Invalid translation content.");
    if(value.size()>16384)return fail(e,"Translation value is too long.");
   }
   if(!value.isEmpty())tmp[key]=value;
  }else if(token==QXmlStreamReader::EndElement)--depth;
 }
 if(r.hasError()||!rootSeen||depth)return fail(e,"Invalid translation XML.");
 out=tmp;return true;
}
bool Strings::load(const QString &root,const QString &locale,QString *e){
 base.clear();local.clear();if(!parse(root+"/values/strings.xml",base,e))return false;
 QString lang=locale.left(2).toLower();
 if(lang=="de"||lang=="es")return parse(root+"/values-"+lang+"/strings.xml",local,e);
 return true;
}
QString exitEggKey(const QDate &d){return d.month()==4&&d.day()==11?"exit_april":d.month()==9&&d.day()==15?"exit_september":QString();}
bool validateQss(const QString &s,QString *e){
 if(s.size()>262144||s.contains(QChar(0)))return fail(e,"Invalid or oversized stylesheet.");
 bool comment=false;QChar quote;bool escape=false;int braces=0,parens=0;QString outside,inside;
 for(int i=0;i<s.size();++i){QChar c=s[i],next=i+1<s.size()?s[i+1]:QChar();
  if(comment){if(c=='*'&&next=='/'){comment=false;++i;}continue;}
  if(!quote.isNull()){if(escape)escape=false;else if(c=='\\')escape=true;else if(c==quote)quote=QChar();continue;}
  if(c=='/'&&next=='*'){comment=true;++i;continue;}
  if(c=='"'||c=='\''){quote=c;continue;}
  if(c=='(')++parens;
  if(c==')'&&--parens<0)return fail(e,"Unbalanced stylesheet parentheses.");
  if(c=='{'){if(braces||outside.trimmed().isEmpty())return fail(e,"Invalid stylesheet selector.");braces=1;outside.clear();inside.clear();}
  else if(c=='}'){if(!braces||parens)return fail(e,"Unbalanced stylesheet braces.");if(!inside.trimmed().isEmpty()&&!inside.contains(':'))return fail(e,"Invalid stylesheet declarations.");braces=0;}
  else if(braces)inside+=c;else outside+=c;
 }
 if(comment||!quote.isNull()||braces||parens||!outside.trimmed().isEmpty())return fail(e,"Incomplete stylesheet.");
 return true;
}
bool pluginPathAllowed(const QString &path,const QString &directory){
 QFileInfo file(path),dir(directory);
 if(!file.isAbsolute()||!dir.isAbsolute()||!file.isFile()||!dir.isDir()||file.isSymLink()||dir.isSymLink())return false;
#ifdef Q_OS_WIN
 const Qt::CaseSensitivity cs=Qt::CaseInsensitive;
#else
 const Qt::CaseSensitivity cs=Qt::CaseSensitive;
#endif
 QString absoluteDir=QDir::cleanPath(dir.absoluteFilePath()),canonicalDir=dir.canonicalFilePath();
 // Comparing the full canonical path also rejects junctions or symlink ancestors.
 return !canonicalDir.isEmpty()&&absoluteDir.compare(canonicalDir,cs)==0
  &&file.absolutePath().compare(absoluteDir,cs)==0
  &&file.canonicalFilePath().compare(QDir::cleanPath(file.absoluteFilePath()),cs)==0
  &&file.size()>0&&file.size()<=128*1024*1024;
}
bool pluginManifestValid(const QJsonObject &metadata){
 if(QJsonDocument(metadata).toJson(QJsonDocument::Compact).size()>16384)return false;
 QJsonObject m=metadata["MetaData"].toObject();
 QString name=m["name"].toString();
 return metadata["IID"].toString()=="xyz.chararom.BunnyPadPlugin/1.0"
  &&m["api"]==QJsonValue(1)&&!name.trimmed().isEmpty()&&name.size()<=128
  &&!name.contains(QChar(0));
}
QString hashFile(const QString &path,QString *e){
 QFile f;if(!openRegular(f,path,e))return QString();
 QCryptographicHash h(QCryptographicHash::Sha256);qint64 total=0;
 while(!f.atEnd()){
  QByteArray bytes=f.read(65536);
  if(f.error()!=QFile::NoError||bytes.isEmpty()||((total+=bytes.size())>128*1024*1024)){
   fail(e,"Cannot hash oversized or unreadable file.");return QString();
  }
  h.addData(bytes);
 }
 return QString::fromLatin1(h.result().toHex());
}
static QString pinKey(const QString &p){return "plugins/pins/"+QString::fromLatin1(QCryptographicHash::hash(QFileInfo(p).absoluteFilePath().toUtf8(),QCryptographicHash::Sha256).toHex());}
bool trusted(QSettings &s,const QString &p){QString h=hashFile(p);return !h.isEmpty()&&s.value(pinKey(p)).toString()==h;}
void trust(QSettings &s,const QString &p,const QString &h){s.setValue(pinKey(p),h);s.sync();}
}
