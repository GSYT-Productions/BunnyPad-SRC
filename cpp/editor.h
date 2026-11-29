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
 void decorations();
public:
 explicit Editor(QWidget *parent=0);
 int gutterWidth()const;
 void paintGutter(QPaintEvent *);
 void duplicateLine();
 void moveLine(int direction);
 void toggleComment(const QString &token);
signals:
 void zoomRequested(int);
 void fileDropped(const QString &);
protected:
 void resizeEvent(QResizeEvent *);
 void changeEvent(QEvent *);
 void wheelEvent(QWheelEvent *);
 void dragEnterEvent(QDragEnterEvent *);
 void dragMoveEvent(QDragMoveEvent *);
 void dropEvent(QDropEvent *);
};
