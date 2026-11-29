// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#pragma once
#include "editor.h"
#include "core.h"
#include "plugin.h"
#include "highlighter.h"
#include <QtPrintSupport>
#include <functional>
class DocView:public QObject {
public:
 explicit DocView(QObject *parent=0):QObject(parent),edit(0),highlighter(0),language(0),highlightLimited(false),diskPrompt(false),diskPending(false),saveWorker(0),editGeneration(0){}
 Editor *edit;
 RuleHighlighter *highlighter;
 bp::Document doc;
 QString languagePath,saveTarget;
 int language;
 bool highlightLimited;
 QFileSystemWatcher diskWatcher;
 QTimer diskTimer;
 QString diskHash,seenDiskHash;
 bool diskPrompt,diskPending;
 QThread *saveWorker;
 quint64 editGeneration;
};
class DocTabs:public QTabWidget {
public:
 explicit DocTabs(QWidget *parent=0):QTabWidget(parent){}
 QTabBar *bar()const{return tabBar();}
};
class Window:public QMainWindow {
 Q_OBJECT
 friend class BenchmarkHarness;
 friend class UiTests;
 QSettings prefs;
 RuleHighlighter *highlighter;
 QComboBox *languagePicker;
 QList<BunnyPadLanguage> languages;
 void selectLanguage(DocView *v=0);
 void offerLanguages(const QList<BunnyPadLanguage> &);
 void applyLanguage(DocView *,int);
 void changeLanguage(int);
 void zoom(int);
 QString documentHash(DocView *v=0)const;
 void watchDocument(DocView *v=0);
 void checkDisk(DocView *v=0);
 bool approveOverwrite(const QString &);
 DocTabs *tabs;
 DocView *cur;
 QList<DocView*> views;
 bool tabsOn;
 QAction *newTabAction,*closeTabAction,*closeOthersAction,*nextTabAction,*previousTabAction;
 DocView *addView();
 DocView *viewAt(int)const;
 DocView *viewFor(QWidget *)const;
 QList<DocView*> orderedViews()const;
 void setCurrent(DocView *);
 void updateTab(DocView *);
 void updateBusy();
 DocView *newTab();
 bool closeTab(DocView *);
 bool closeOthers(DocView *);
 void cycleTab(int);
 void applyTabs(bool);
 bool setTabsPreference(bool);
 void tabMenus();
 void loadInto(DocView *,const bp::Document &);
 void writeSession();
 void clearRecovery();

 bp::Strings strings;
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
 double lastSaveUiMs,lastSaveTotalMs;
 bool lastSaveOk;
 QString trKey(const QString &)const;
 QAction *action(QMenu *,const QString &,const QKeySequence &,const std::function<void()> &,const QString &icon=QString());
 void menus();
 void recent();
 void remember(const QString &);
 bool maybeSave();
 bool save(bool as=false,bool background=false);
 bool startSave(DocView *,const bp::Document &,bool,const QElapsedTimer &);
 bool open(const QString &);
 void newDocument();
 void updateStatus();
 void applyTheme();
 void applyNative(bool on);
 bool resetTheme(QString *error=0);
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
 bool exportPdf(const QString &,QString *);
 void pluginManager();
 void loadPlugins();
 bool enablePlugin(const QString &,bool interactive);
 void dialog(const QString &,const QString &,const QString &icon=QString(),const std::function<void()> &click=std::function<void()>());
 void cake();
 void credits();
 void downloads();
 void support();
 void about();void sysinfo();
protected:
 void closeEvent(QCloseEvent *);
 bool eventFilter(QObject *,QEvent *);
public:
 explicit Window();
 ~Window();
 void openArgument(const QString &);
};
