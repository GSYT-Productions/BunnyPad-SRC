// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "editor.h"
#include "core.h"
#include <QTextBlock>
Gutter::Gutter(Editor *e):QWidget(e),editor(e){}
QSize Gutter::sizeHint()const{return QSize(editor->gutterWidth(),0);}
void Gutter::paintEvent(QPaintEvent *e){editor->paintGutter(e);}
Editor::Editor(QWidget *p):QPlainTextEdit(p),gutter(new Gutter(this)){
 setFrameShape(QFrame::NoFrame);
 connect(this,&QPlainTextEdit::cursorPositionChanged,this,&Editor::decorations);
 connect(this,&QPlainTextEdit::textChanged,this,&Editor::decorations);
 connect(this,&QPlainTextEdit::blockCountChanged,this,[this](int){setViewportMargins(gutterWidth(),0,0,0);gutter->update();});
 connect(this,&QPlainTextEdit::updateRequest,this,[this](const QRect &r,int dy){if(dy)gutter->scroll(0,dy);else gutter->update(0,r.y(),gutter->width(),r.height());setViewportMargins(gutterWidth(),0,0,0);});
 setViewportMargins(gutterWidth(),0,0,0);
}
int Editor::gutterWidth()const{return 18+fontMetrics().boundingRect(QString::number(qMax(1,blockCount()))).width();}
void Editor::changeEvent(QEvent *e){QPlainTextEdit::changeEvent(e);if(e->type()==QEvent::PaletteChange||e->type()==QEvent::StyleChange){decorations();gutter->update();}}
void Editor::resizeEvent(QResizeEvent *e){QPlainTextEdit::resizeEvent(e);QRect r=contentsRect();gutter->setGeometry(r.left(),r.top(),gutterWidth(),viewport()->height());}
void Editor::paintGutter(QPaintEvent *e){
 QPainter p(gutter);p.setClipRect(e->rect());
 // Paint the editor's own styled background underneath first, so the tint never depends on how the platform composites child widgets (and can never stack into a black block).
 if(qApp->styleSheet().isEmpty())p.fillRect(e->rect(),palette().base());
 else{QStyleOption opt;opt.initFrom(this);opt.rect=rect();p.save();p.translate(-gutter->pos());style()->drawPrimitive(QStyle::PE_Widget,&opt,&p,this);p.restore();}
 QColor gb=palette().alternateBase().color();gb.setAlpha(60);p.fillRect(e->rect(),gb);QColor gt=palette().color(QPalette::Text);gt.setAlpha(190);p.setPen(gt);
 QTextBlock b=firstVisibleBlock();int i=b.blockNumber();qreal top=blockBoundingGeometry(b).translated(contentOffset()).top();
 while(b.isValid()&&top<=e->rect().bottom()){
  qreal height=blockBoundingRect(b).height();
  if(b.isVisible()&&top+height>=e->rect().top())p.drawText(0,int(top),gutter->width()-7,fontMetrics().height(),Qt::AlignRight,QString::number(i+1));
  b=b.next();top+=height;++i;
 }
}

void Editor::wheelEvent(QWheelEvent *e){
 if(e->modifiers()&Qt::ControlModifier){int delta=e->angleDelta().y();if(delta)emit zoomRequested(delta>0?1:-1);e->accept();return;}
 QPlainTextEdit::wheelEvent(e);
}
static bool localDocument(const QMimeData *mime){
 if(!mime->hasUrls()||mime->urls().size()!=1||!mime->urls().first().isLocalFile())return false;
 QString path=mime->urls().first().toLocalFile();
 return !bp::pathIdentity(path).isEmpty()&&QFileInfo(path).isFile();
}
void Editor::dragEnterEvent(QDragEnterEvent *e){
 if(e->mimeData()->hasUrls()){if(localDocument(e->mimeData()))e->acceptProposedAction();else e->ignore();return;}
 QPlainTextEdit::dragEnterEvent(e);
}
void Editor::dragMoveEvent(QDragMoveEvent *e){
 if(e->mimeData()->hasUrls()){if(localDocument(e->mimeData()))e->acceptProposedAction();else e->ignore();return;}
 QPlainTextEdit::dragMoveEvent(e);
}
void Editor::dropEvent(QDropEvent *e){
 if(e->mimeData()->hasUrls()){if(localDocument(e->mimeData())){emit fileDropped(e->mimeData()->urls().first().toLocalFile());e->acceptProposedAction();}else e->ignore();return;}
 QPlainTextEdit::dropEvent(e);
}
void Editor::duplicateLine(){
 QTextCursor c=textCursor();QString text=c.block().text();int column=c.positionInBlock();
 c.beginEditBlock();c.movePosition(QTextCursor::EndOfBlock);c.insertText("\n"+text);c.endEditBlock();
 c.setPosition(c.block().position()+qMin(column,text.size()));setTextCursor(c);
}
void Editor::moveLine(int direction){
 QTextCursor cursor=textCursor();QTextBlock current=cursor.block();
 QTextBlock other=direction<0?current.previous():current.next();if(!other.isValid())return;
 int column=cursor.positionInBlock(),first=qMin(current.position(),other.position());
 QString a=current.text(),b=other.text();QTextCursor edit(document());edit.beginEditBlock();
 edit.setPosition(first);edit.setPosition(qMax(current.position()+a.size(),other.position()+b.size()),QTextCursor::KeepAnchor);
 edit.insertText(direction<0?a+"\n"+b:b+"\n"+a);edit.endEditBlock();
 cursor.setPosition(first+(direction<0?0:b.size()+1)+qMin(column,a.size()));setTextCursor(cursor);
}
void Editor::toggleComment(const QString &token){
 if(token.isEmpty())return;
 QTextCursor cursor=textCursor();int start=cursor.selectionStart(),end=cursor.selectionEnd();
 QTextBlock first=document()->findBlock(start),last=document()->findBlock(end);
 if(cursor.hasSelection()&&end==last.position())last=last.previous();
 bool remove=true;
 for(QTextBlock b=first;b.isValid()&&b.blockNumber()<=last.blockNumber();b=b.next())
  if(!b.text().trimmed().startsWith(token))remove=false;
 QTextCursor edit(document());edit.beginEditBlock();
 for(QTextBlock b=last;b.isValid()&&b.blockNumber()>=first.blockNumber();b=b.previous()){
  QString text=b.text();int indent=0;while(indent<text.size()&&text[indent].isSpace())++indent;
  edit.setPosition(b.position()+indent);
  if(remove)edit.setPosition(edit.position()+token.size(),QTextCursor::KeepAnchor);
  edit.insertText(remove?QString():token);
 }
 edit.endEditBlock();
}
void Editor::decorations(){
 QList<QTextEdit::ExtraSelection> selections;QTextCursor cursor=textCursor();
 QTextEdit::ExtraSelection line;line.cursor=cursor;line.cursor.clearSelection();
 QColor hl=palette().color(QPalette::Text);hl.setAlpha(34);line.format.setBackground(hl);line.format.setProperty(QTextFormat::FullWidthSelection,true);selections<<line;
 // Textual bracket matching is bounded, and does not parse language semantics.
 const QString opens="([{",closes=")]}";int pos=cursor.position(),index=-1,direction=1;
 QChar ch=document()->characterAt(pos);
 if(!opens.contains(ch)&&!closes.contains(ch)&&pos>0){--pos;ch=document()->characterAt(pos);}
 if((index=opens.indexOf(ch))>=0)direction=1;
 else if((index=closes.indexOf(ch))>=0)direction=-1;
 if(index>=0){int depth=0;
  for(int p=pos,steps=0;p>=0&&p<document()->characterCount()-1&&steps<10000;p+=direction,++steps){
   QChar c=document()->characterAt(p);
   if(c==(direction>0?opens[index]:closes[index]))++depth;
   if(c==(direction>0?closes[index]:opens[index])&&--depth==0){
    int positions[2]={pos,p};
    for(int i=0;i<2;++i){QTextEdit::ExtraSelection s;s.cursor=QTextCursor(document());s.cursor.setPosition(positions[i]);s.cursor.movePosition(QTextCursor::NextCharacter,QTextCursor::KeepAnchor);s.format.setBackground(palette().highlight());s.format.setForeground(palette().highlightedText());selections<<s;}break;
   }
  }
 }
 setExtraSelections(selections);
}
