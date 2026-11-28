// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#pragma once
#include <QtCore>
#include <QTextCodec>
namespace bp {
const int MaxBytes=16*1024*1024;
const int MaxSessionDocuments=32;
const qint64 MaxSessionChars=2*qint64(MaxBytes);
bool readAsset(const QString &path,qint64 limit,QByteArray &out,QString *error=0);
struct Document { QString text,path,encoding,ending,diskFingerprint; Document():encoding("utf-8"),ending("\n"){} };
bool decode(const QByteArray &,Document &,QString *);
bool encode(const Document &,QByteArray &,QString *);
bool read(const QString &,Document &,QString *);
bool atomicWrite(const QString &,const QByteArray &,QString *);
bool save(const Document &,QString *,QString *fingerprint=0);
bool writablePath(const QString &,QString *error=0);
QString pathIdentity(const QString &);
bool samePath(const QString &,const QString &);
struct SessionEntry { Document document;bool dirty;SessionEntry():dirty(false){} };
bool parseSessions(const QByteArray &,QList<SessionEntry> &,int &,QString *);
bool saveSessions(const QString &,const QList<SessionEntry> &,int active,QString *);
bool loadSessions(const QString &,QList<SessionEntry> &,int &active,QString *);
bool saveSession(const QString &,const Document &,QString *);
bool loadSession(const QString &,Document &,QString *);
bool parseTranslation(const QByteArray &,QMap<QString,QString> &,QString *error=0);
class Strings {
 QMap<QString,QString> base,local;
 bool parse(const QString &,QMap<QString,QString> &,QString *);
public:
 bool load(const QString &,const QString &,QString *error=0);
 QString get(const QString &k)const{return local.value(k,base.value(k,k));}
};
QString exitEggKey(const QDate &);
bool validateQss(const QString &,QString *error=0);
bool pluginPathAllowed(const QString &path,const QString &directory);
bool pluginManifestValid(const QJsonObject &metadata);
QString hashFile(const QString &,QString *error=0);
bool trusted(QSettings &,const QString &);
void trust(QSettings &,const QString &,const QString &);
struct Scan {QString format;QStringList flags;bool valid;Scan():valid(false){}};
Scan scanBinary(const QByteArray &);
}
