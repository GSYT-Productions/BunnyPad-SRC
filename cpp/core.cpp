// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "core.h"
namespace bp {
static bool fail(QString *e,const QString &s){if(e)*e=s;return false;}
bool decode(const QByteArray &bytes,Document &out,QString *e){
 if(bytes.size()>MaxBytes)return fail(e,"This file exceeds the 16 MiB limit.");
 Document d;QByteArray b=bytes,codec="UTF-8";bool bom=false;
 if(b.startsWith("\xef\xbb\xbf")){d.encoding="utf-8-bom";b.remove(0,3);bom=true;}
 else if(b.startsWith("\xff\xfe")){d.encoding="utf-16-le";codec="UTF-16LE";b.remove(0,2);bom=true;}
 else if(b.startsWith("\xfe\xff")){d.encoding="utf-16-be";codec="UTF-16BE";b.remove(0,2);bom=true;}
 QTextCodec::ConverterState state;
 d.text=QTextCodec::codecForName(codec)->toUnicode(b.constData(),b.size(),&state);
 if(state.invalidChars||state.remainingChars){
  if(bom)return fail(e,"Invalid encoded text.");
  d.encoding="latin-1";d.text=QString::fromLatin1(b);
 }
 if(d.text.contains(QChar(0)))return fail(e,"Binary NUL characters are not supported.");
 d.ending=d.text.contains("\r\n")?"\r\n":d.text.contains('\r')?"\r":"\n";
 d.text.replace("\r\n","\n");d.text.replace('\r','\n');out=d;return true;
}
bool encode(const Document &d,QByteArray &out,QString *e){
 if(d.text.contains(QChar(0)))return fail(e,"Binary NUL characters are not supported.");
 if(d.ending!="\n"&&d.ending!="\r\n"&&d.ending!="\r")return fail(e,"Invalid line ending.");
 QString t=d.text;t.replace("\n",d.ending);QByteArray b;
 if(d.encoding=="utf-8"||d.encoding=="utf-8-bom"){
  b=t.toUtf8();if(d.encoding=="utf-8-bom")b.prepend("\xef\xbb\xbf");
 }else{
  const char *codec=d.encoding=="utf-16-le"?"UTF-16LE":d.encoding=="utf-16-be"?"UTF-16BE":d.encoding=="latin-1"?"ISO-8859-1":0;
  if(!codec)return fail(e,"Unsupported encoding.");
  QTextCodec::ConverterState state(QTextCodec::IgnoreHeader);
  b=QTextCodec::codecForName(codec)->fromUnicode(t.constData(),t.size(),&state);
  if(state.invalidChars)return fail(e,"Encoding cannot represent the document. Choose UTF-8.");
  if(d.encoding=="utf-16-le")b.prepend("\xff\xfe");
  if(d.encoding=="utf-16-be")b.prepend("\xfe\xff");
 }
 if(b.size()>MaxBytes)return fail(e,"This document exceeds the 16 MiB limit.");
 out=b;return true;
}
bool read(const QString &path,Document &d,QString *e){
 QFile f(path);if(!f.open(QIODevice::ReadOnly))return fail(e,f.errorString());
 Document x;if(!decode(f.read(MaxBytes+1),x,e))return false;
 x.path=QFileInfo(path).absoluteFilePath();d=x;return true;
}
bool atomicWrite(const QString &path,const QByteArray &b,QString *e){
 // QSaveFile uses a sibling temporary file and atomic replacement, without direct-write fallback.
 if(QFileInfo(path).isSymLink())return fail(e,"Refusing to replace a symbolic link. Use Save As.");
 QSaveFile f(path);f.setDirectWriteFallback(false);
 if(!f.open(QIODevice::WriteOnly))return fail(e,f.errorString());
 if(f.write(b)!=b.size())return fail(e,f.errorString());
 if(!f.commit())return fail(e,f.errorString());return true;
}
bool save(const Document &d,QString *e){QByteArray b;return encode(d,b,e)&&atomicWrite(d.path,b,e);}
bool saveSession(const QString &path,const Document &d,QString *e){
 QJsonObject o;o["version"]=1;o["path"]=d.path;o["text"]=d.text;o["encoding"]=d.encoding;o["ending"]=d.ending;
 return atomicWrite(path,QJsonDocument(o).toJson(QJsonDocument::Compact),e);
}
bool loadSession(const QString &path,Document &d,QString *e){
 QFile f(path);if(!f.open(QIODevice::ReadOnly))return fail(e,f.errorString());
 QByteArray b=f.read(MaxBytes*8+1);if(b.size()>MaxBytes*8)return fail(e,"Recovery file too large.");
 QJsonParseError pe;QJsonObject o=QJsonDocument::fromJson(b,&pe).object();
 if(pe.error||o["version"].toInt()!=1||!o["text"].isString()||!o["path"].isString())return fail(e,"Invalid recovery file.");
 Document x;x.text=o["text"].toString();x.path=o["path"].toString();x.encoding=o["encoding"].toString();x.ending=o["ending"].toString();
 QByteArray check;if(!encode(x,check,e))return false;d=x;return true;
}
bool Strings::parse(const QString &path,QMap<QString,QString> &out,QString *e){
 QFile f(path);if(!f.open(QIODevice::ReadOnly))return fail(e,f.errorString());
 QXmlStreamReader r(&f);QMap<QString,QString> tmp;
 while(!r.atEnd()){r.readNext();if(r.isStartElement()&&r.name()==QLatin1String("string")){
  QString k=r.attributes().value("name").toString(),v=r.readElementText();
  if(!k.isEmpty()&&!v.isEmpty())tmp[k]=v;
 }}
 if(r.hasError())return fail(e,r.errorString());out=tmp;return true;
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
  if(c=='(')++parens;if(c==')'&&--parens<0)return fail(e,"Unbalanced stylesheet parentheses.");
  if(c=='{'){if(braces||outside.trimmed().isEmpty())return fail(e,"Invalid stylesheet selector.");braces=1;outside.clear();inside.clear();}
  else if(c=='}'){if(!braces||parens)return fail(e,"Unbalanced stylesheet braces.");if(!inside.trimmed().isEmpty()&&!inside.contains(':'))return fail(e,"Invalid stylesheet declarations.");braces=0;}
  else if(braces)inside+=c;else outside+=c;
 }
 if(comment||!quote.isNull()||braces||parens||!outside.trimmed().isEmpty())return fail(e,"Incomplete stylesheet.");
 return true;
}
QString hashFile(const QString &path,QString *e){
 QFile f(path);if(!f.open(QIODevice::ReadOnly)){fail(e,f.errorString());return QString();}
 QCryptographicHash h(QCryptographicHash::Sha256);
 if(!h.addData(&f)){fail(e,"Cannot hash plugin.");return QString();}
 return QString::fromLatin1(h.result().toHex());
}
static QString pinKey(const QString &p){return "plugins/pins/"+QString::fromLatin1(QCryptographicHash::hash(QFileInfo(p).absoluteFilePath().toUtf8(),QCryptographicHash::Sha256).toHex());}
bool trusted(QSettings &s,const QString &p){QString h=hashFile(p);return !h.isEmpty()&&s.value(pinKey(p)).toString()==h;}
void trust(QSettings &s,const QString &p,const QString &h){s.setValue(pinKey(p),h);s.sync();}
}
