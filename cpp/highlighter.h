// SPDX-License-Identifier: Apache-2.0
#pragma once
#include "plugin.h"
#include <QSyntaxHighlighter>
#include <QRegularExpression>
#include <QElapsedTimer>
#include <QWidget>
class RuleHighlighter:public QSyntaxHighlighter {
 Q_OBJECT
 struct Rule { QRegularExpression start,end;QString role;int state; };
 QList<Rule> rules;
 QWidget *editor;
 QMap<QString,QWidget*> swatches;
 bool stopped;
 QTextCharFormat formatFor(const QString &)const;
 void stop();
protected:
 void highlightBlock(const QString &);
public:
 explicit RuleHighlighter(QTextDocument *,QWidget *);
 bool setLanguage(const BunnyPadLanguage &);
 bool isLimited()const{return stopped;}
 void refreshColors();
signals:
 void limited();
};
