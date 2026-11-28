// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "editor.h"
#include <QTextBlock>
Gutter::Gutter(Editor *e):QWidget(e),editor(e){}
QSize Gutter::sizeHint()const{return QSize(editor->gutterWidth(),0);}
void Gutter::paintEvent(QPaintEvent *e){editor->paintGutter(e);}
Editor::Editor(QWidget *p):QPlainTextEdit(p),gutter(new Gutter(this)){
 setFrameShape(QFrame::NoFrame);
 connect(this,&QPlainTextEdit::blockCountChanged,this,[this](int){setViewportMargins(gutterWidth(),0,0,0);gutter->update();});
 connect(this,&QPlainTextEdit::updateRequest,this,[this](const QRect &r,int dy){if(dy)gutter->scroll(0,dy);else gutter->update(0,r.y(),gutter->width(),r.height());setViewportMargins(gutterWidth(),0,0,0);});
 setViewportMargins(gutterWidth(),0,0,0);
}
int Editor::gutterWidth()const{return 18+fontMetrics().boundingRect(QString::number(qMax(1,blockCount()))).width();}
void Editor::resizeEvent(QResizeEvent *e){QPlainTextEdit::resizeEvent(e);QRect r=contentsRect();gutter->setGeometry(r.left(),r.top(),gutterWidth(),r.height());}
void Editor::paintGutter(QPaintEvent *e){
 QPainter p(gutter);p.fillRect(e->rect(),palette().alternateBase());p.setPen(palette().color(QPalette::Disabled,QPalette::Text));
 QTextBlock b=firstVisibleBlock();int i=b.blockNumber();qreal top=blockBoundingGeometry(b).translated(contentOffset()).top();
 while(b.isValid()&&top<=e->rect().bottom()){
  qreal height=blockBoundingRect(b).height();
  if(b.isVisible()&&top+height>=e->rect().top())p.drawText(0,int(top),gutter->width()-7,fontMetrics().height(),Qt::AlignRight,QString::number(i+1));
  b=b.next();top+=height;++i;
 }
}
