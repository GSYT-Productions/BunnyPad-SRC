// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#pragma once
#include <QtPlugin>
#include <QStringList>
class BunnyPadPlugin {
public:
 virtual ~BunnyPadPlugin(){}
 virtual int apiVersion()const=0;
 virtual QStringList actions()const=0;
 virtual QString transform(int action,const QString &text)=0;
 virtual void opened(const QString &path)=0;
 virtual void saved(const QString &path)=0;
};
#define BunnyPadPlugin_iid "xyz.chararom.BunnyPadPlugin/1.0"
Q_DECLARE_INTERFACE(BunnyPadPlugin,BunnyPadPlugin_iid)

// Optional non-editing actions. Separate IID preserves the API 1.0 ABI.
class QWidget;
class BunnyPadToolPlugin {
public:
 virtual ~BunnyPadToolPlugin(){}
 virtual void runTool(int action,const QString &document,QWidget *parent)=0;
 virtual QStringList helpActions()const=0;
 virtual void showHelp(int action,QWidget *parent)=0;
};
#define BunnyPadToolPlugin_iid "xyz.chararom.BunnyPadToolPlugin/1.0"
Q_DECLARE_INTERFACE(BunnyPadToolPlugin,BunnyPadToolPlugin_iid)
