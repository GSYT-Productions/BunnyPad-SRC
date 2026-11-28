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
