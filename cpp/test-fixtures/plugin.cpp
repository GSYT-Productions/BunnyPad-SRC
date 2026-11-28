// SPDX-License-Identifier: Apache-2.0
#include "../plugin.h"
#include <QObject>
class Fixture:public QObject,public BunnyPadPlugin{
 Q_OBJECT
 Q_PLUGIN_METADATA(IID BunnyPadPlugin_iid FILE "../sample/sample.json")
 Q_INTERFACES(BunnyPadPlugin)
public:
 int apiVersion()const{
#ifdef FIXTURE_BAD_VERSION
  return 2;
#else
  return 1;
#endif
 }
 QStringList actions()const{
#ifdef FIXTURE_BAD_ACTIONS
  QStringList names;for(int i=0;i<65;++i)names<<"action";return names;
#else
  return QStringList()<<"Null result";
#endif
 }
 QString transform(int,const QString &){return QString();}
 void opened(const QString &){}
 void saved(const QString &){}
};
#include "plugin.moc"
