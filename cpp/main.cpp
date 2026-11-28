// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "window.h"
int main(int argc,char **argv){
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
 else if(args.size()>1)w.openArgument(args.at(1));
 return app.exec();
}
