// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include <QObject>
#include "../plugin.h"
class Sample:public QObject,public BunnyPadPlugin{
 Q_OBJECT
 Q_PLUGIN_METADATA(IID BunnyPadPlugin_iid FILE "sample.json")
 Q_INTERFACES(BunnyPadPlugin)
public:
 int apiVersion()const{return 1;}
 QStringList actions()const{return QStringList()<<"Uppercase document";}
 QString transform(int,const QString &t){return t.toUpper();}
 void opened(const QString &){}
 void saved(const QString &){}
};
#include "sample.moc"
