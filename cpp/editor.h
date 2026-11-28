// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#pragma once
#include <QtWidgets>
class Editor;
class Gutter:public QWidget {
 Editor *editor;
public:
 explicit Gutter(Editor *);
 QSize sizeHint()const;
protected:
 void paintEvent(QPaintEvent *);
};
class Editor:public QPlainTextEdit {
 Q_OBJECT
 Gutter *gutter;
public:
 explicit Editor(QWidget *parent=0);
 int gutterWidth()const;
 void paintGutter(QPaintEvent *);
protected:
 void resizeEvent(QResizeEvent *);
};
