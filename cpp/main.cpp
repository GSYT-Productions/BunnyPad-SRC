// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "window.h"
#include "dllpolicy.h"
int main(int argc,char **argv){
 if(!restrictDllSearch())return 3;
 qunsetenv("QT_PLUGIN_PATH");qunsetenv("QT_QPA_PLATFORM_PLUGIN_PATH");
 // Do not search the working/document directory for Qt platform or image plugins.
 #if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
 QCoreApplication::setLibraryPaths(QStringList()<<QLibraryInfo::path(QLibraryInfo::PluginsPath));
#else
 QCoreApplication::setLibraryPaths(QStringList()<<QLibraryInfo::location(QLibraryInfo::PluginsPath));
#endif
 QApplication app(argc,argv);
 app.setOrganizationName("BunnyPad");app.setApplicationName("BunnyPad");
 Window w;w.show();
 QStringList args=app.arguments();
 if(args.contains("--smoke-test"))QTimer::singleShot(150,&app,SLOT(quit()));
 else for(int i=1;i<args.size();++i){
  if(args.at(i)=="--safe-mode")continue;
  if(args.at(i)=="--"){if(i+1<args.size())w.openArgument(args.at(i+1));break;}
  w.openArgument(args.at(i));break;
 }
 return app.exec();
}
