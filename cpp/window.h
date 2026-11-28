// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#pragma once
#include "editor.h"
#include "core.h"
#include "plugin.h"
#include "highlighter.h"
#include <QtPrintSupport>
#include <functional>
class Window:public QMainWindow {
 Q_OBJECT
 friend class BenchmarkHarness;
 friend class UiTests;
 QSettings prefs;
 RuleHighlighter *highlighter;
 QComboBox *languagePicker;
 QList<BunnyPadLanguage> languages;
 QString languagePath;
 bool highlightLimited;
 void selectLanguage();
 void changeLanguage(int);
 void zoom(int);
 QFileSystemWatcher diskWatcher;
 QTimer diskTimer;
 QString diskHash,seenDiskHash;
 bool diskPrompt;
 QString documentHash()const;
 void watchDocument();
 void checkDisk();
 bool approveOverwrite(const QString &);

 bp::Strings strings;
 bp::Document doc;
 Editor *edit;
 QToolBar *tools;
 QMenu *recentMenu,*pluginMenu,*helpMenu;
 QWidget *findBar;
 QLineEdit *query,*replacement;
 QCheckBox *regex,*caseSensitive;
 QLabel *findState;
 QTimer recoveryTimer;
 QString recoveryPath;
 QLockFile *sessionLock;
 QPalette systemPalette;
 QList<BunnyPadPlugin*> plugins;
 bool recoveryWarned;
 QThread *saveWorker;
 quint64 editGeneration;
 double lastSaveUiMs,lastSaveTotalMs;
 bool lastSaveOk;
 QString trKey(const QString &)const;
 QAction *action(QMenu *,const QString &,const QKeySequence &,const std::function<void()> &,const QString &icon=QString());
 void menus();
 void recent();
 void remember(const QString &);
 bool maybeSave();
 bool save(bool as=false,bool background=false);
 bool startSave(const bp::Document &,bool,const QElapsedTimer &);
 bool open(const QString &);
 void newDocument();
 void updateStatus();
 void applyTheme();
 void customizeTheme();
 bool applyQss(const QString &,QString *error=0);
 QString currentQss;
 void preferences();
 void showFind();
 bool find(bool backwards=false);
 void replaceOne();
 void replaceAll();
 void recover();
 void snapshot();
 void printDocument(bool pdf);
 void pluginManager();
 void loadPlugins();
 bool enablePlugin(const QString &,bool interactive);
 void dialog(const QString &,const QString &,const QString &icon=QString(),const std::function<void()> &click=std::function<void()>());
 void cake();
 void credits();
 void downloads();
 void support();
 void about();
protected:
 void closeEvent(QCloseEvent *);
public:
 explicit Window();
 ~Window();
 void openArgument(const QString &);
};
