// SPDX-License-Identifier: Apache-2.0
#include "interpreter.h"
#include <QElapsedTimer>
#include <QMap>
#include <QVector>
#include <QtGlobal>
#include <cmath>
#include <stdexcept>
namespace bnu {
namespace {
struct Value {
 bool text; double number; QString string;
 explicit Value(double n=0):text(false),number(n){}
 explicit Value(const QString &s):text(true),number(0),string(s){}
 QString str()const{return text?string:QString::number(number,'g',15);}
 bool truth()const{return text?!string.isEmpty():number!=0;}
};
struct Engine {
 Limits lim; Result result; Input input; Popup popup; int popups=0; QElapsedTimer clock; qint64 waiting=0;
 QStringList lines; QMap<QString,Value> vars; int line=0,depth=0;
 void fail(const QString &s){throw std::runtime_error(QString("Line %1: %2").arg(line+1).arg(s).toUtf8().constData());}
 void tick(){if(++result.steps>lim.steps)fail("hop limit reached");if(clock.elapsed()-waiting>lim.milliseconds)fail("time limit reached");}
 Value checked(Value v){if(v.text&&v.string.size()>lim.string)fail("carrot too large");if(!v.text&&!std::isfinite(v.number))fail("number out of range");return v;}
 void put(const QString &name,const Value &v){
  if(name.isEmpty()||!(name[0].isLetter()||name[0]=='_'))fail("invalid carrot name");
  for(int i=0;i<name.size();++i)if(!(name[i].isLetterOrNumber()||name[i]=='_'))fail("invalid carrot name");
  if(!vars.contains(name)&&vars.size()>=lim.variables)fail("too many carrots");
  vars.insert(name,checked(v));
 }
 struct Expr {
  Engine &e; QString s,token; int pos=0,level=0; bool quoted=false;
  Expr(Engine &engine,const QString &text):e(engine),s(text){next();}
  void next(){
   e.tick();while(pos<s.size()&&s[pos].isSpace())++pos;token.clear();quoted=false;
   if(pos==s.size())return;
   QChar c=s[pos++];
   if(c=='"'){
    quoted=true;bool end=false;
    while(pos<s.size()){QChar x=s[pos++];if(x=='"'){end=true;break;}
     if(x=='\\'){if(pos==s.size())e.fail("unfinished escape");x=s[pos++];if(x=='n')x='\n';else if(x=='t')x='\t';else if(x!='"'&&x!='\\')e.fail("unknown escape");}
     token+=x;
    }if(!end)e.fail("unfinished string");return;
   }
   token=c;
   if(c.isDigit()||c=='.'){while(pos<s.size()&&(s[pos].isDigit()||s[pos]=='.'))token+=s[pos++];}
   else if(c.isLetter()||c=='_'){while(pos<s.size()&&(s[pos].isLetterOrNumber()||s[pos]=='_'))token+=s[pos++];}
   else if(pos<s.size()&&s[pos]=='='&&(c=='='||c=='!'||c=='<'||c=='>'))token+=s[pos++];
  }
  bool is(const char *v)const{return !quoted&&token==QLatin1String(v);}
  Value atom(){
   if(++level>e.lim.nesting)e.fail("expression nest too deep");
   Value v;
   if(is("(")){next();v=compare();if(!is(")"))e.fail("expected )");next();}
   else if(is("-")||is("+")){bool neg=is("-");next();v=atom();if(v.text)e.fail("expected number");if(neg)v.number=-v.number;}
   else if(quoted){v=Value(token);next();}
   else {bool ok=false;double n=token.toDouble(&ok);if(ok)v=Value(n);else if(e.vars.contains(token))v=e.vars.value(token);else e.fail("unknown carrot or expression");next();}
   --level;return e.checked(v);
  }
  Value mul(){Value a=atom();while(is("*")||is("/")){bool div=is("/");next();Value b=atom();if(a.text||b.text)e.fail("expected numbers");if(div&&b.number==0)e.fail("division by zero");a=e.checked(Value(div?a.number/b.number:a.number*b.number));}return a;}
  Value add(){Value a=mul();while(is("+")||is("-")){bool plus=is("+");next();Value b=mul();if(plus&&(a.text||b.text))a=e.checked(Value(a.str()+b.str()));else{if(a.text||b.text)e.fail("expected numbers");a=e.checked(Value(plus?a.number+b.number:a.number-b.number));}}return a;}
  Value compare(){Value a=add();while(is("==")||is("!=")||is("<")||is(">")||is("<=")||is(">=")){QString op=token;next();Value b=add();int cmp;
   if(a.text!=b.text)e.fail("cannot compare text and numbers");
   if(a.text)cmp=QString::compare(a.string,b.string);else cmp=a.number<b.number?-1:(a.number>b.number?1:0);
   a=Value(op=="=="?cmp==0:op=="!="?cmp!=0:op=="<"?cmp<0:op==">"?cmp>0:op=="<="?cmp<=0:cmp>=0);
  }return a;}
  Value eval(){Value v=compare();if(quoted||!token.isEmpty())e.fail("unexpected expression token");return v;}
 };
 Value eval(const QString &s){return Expr(*this,s).eval();}
 void print(const QString &s){if(s.size()+1>lim.output-result.output.size())fail("burrow output full");result.output+=s+'\n';}
 bool isStart(const QString &s)const{return s.startsWith("SNIFF ")||s.startsWith("HOP ");}
 int match(int start,int end,QString closer,int *otherwise=0){
  int nesting=0;
  for(int i=start+1;i<end;++i){tick();QString s=lines[i];
   if(isStart(s)){if(++nesting>lim.nesting)fail("burrow nest too deep");}
   else if(s=="UNSNIFF"||s=="LANDED"){
    if(!nesting){if(s!=closer){line=i;fail("mismatched block ending");}return i;}--nesting;
   }else if(!nesting&&(s=="NOPE?"||s.startsWith("NOPE? "))&&otherwise){if(*otherwise!=-1){line=i;fail("duplicate NOPE?");}*otherwise=i;}
  }fail("missing "+closer);return end;
 }
 bool block(int begin,int end){
  if(++depth>lim.nesting)fail("burrow nest too deep");
  for(int i=begin;i<end;++i){line=i;tick();QString s=lines[i];if(s.isEmpty()||s.startsWith("~"))continue;
   if(s=="FLOP"){--depth;return false;}
   if(s=="BINKY"){print("(\\_/) hop!");continue;}
   if(s.startsWith("POPUP ")){
    Expr x(*this,s.mid(6));Value t=x.compare(),m=x.compare();
    if(x.quoted||!x.token.isEmpty())fail("expected POPUP title text");
    if(++popups>lim.popups)fail(QString("too many popups, at most %1 per run").arg(lim.popups));
    QString title=t.str().left(lim.popupTitle),body=m.str().left(lim.popupText);
    if(!popup)print("[popup] "+title+": "+body);
    else{tick();qint64 before=clock.elapsed();popup(title,body);waiting+=clock.elapsed()-before;}
    continue;
   }
   if(s.startsWith("THUMP ")){print(eval(s.mid(6)).str());continue;}
   if(s.startsWith("CARROT ")){int eq=s.indexOf('=',7);if(eq<0)fail("expected =");QString name=s.mid(7,eq-7).trimmed();Value v=eval(s.mid(eq+1));put(name,v);continue;}
   if(s.startsWith("NIBBLE ")){QString value;tick();qint64 before=clock.elapsed();if(!input||!input(s.mid(7).trimmed(),value))fail("nibble cancelled");waiting+=clock.elapsed()-before;put(s.mid(7).trimmed(),Value(value));continue;}
   if(s.startsWith("SNIFF ")){
    int alt=-1,close=match(i,end,"UNSNIFF",&alt);
    bool yes=eval(s.mid(6)).truth();
    int found=i+1;while(found<close&&(lines[found].isEmpty()||lines[found].startsWith("~")))++found;
    if(found>=close||!(lines[found]=="FOUND?"||lines[found].startsWith("FOUND? ")))fail("expected FOUND?");
    if(alt!=-1&&alt<found)fail("NOPE? before FOUND?");
    int first=yes?found:alt,stop=yes?(alt==-1?close:alt):close;
    if(first!=-1){
     QString inlineStmt=lines[first].mid(yes?6:5).trimmed();
     if(!inlineStmt.isEmpty()){QString old=lines[first];lines[first]=inlineStmt;bool go=block(first,first+1);lines[first]=old;if(!go){--depth;return false;}}
     if(!block(first+1,stop)){--depth;return false;}
    }i=close;continue;
   }
   if(s.startsWith("HOP ")){
    int close=match(i,end,"LANDED");int from=s.indexOf(" FROM "),to=s.indexOf(" TO ",from+6);
    if(from<5||to<0)fail("expected HOP name FROM expression TO expression");
    QString name=s.mid(4,from-4).trimmed();Value a=eval(s.mid(from+6,to-from-6)),b=eval(s.mid(to+4));
    if(a.text||b.text||std::floor(a.number)!=a.number||std::floor(b.number)!=b.number||std::fabs(a.number)>1e9||std::fabs(b.number)>1e9)fail("loop bounds must be integers within one billion");
    double step=a.number<=b.number?1:-1;
    for(double n=a.number;step>0?n<=b.number:n>=b.number;n+=step){line=i;tick();put(name,Value(n));if(!block(i+1,close)){--depth;return false;}}
    i=close;continue;
   }
   fail("unknown statement");
  }--depth;return true;
 }
};
}
Result run(const QString &source,const Input &input,const Limits &limits,const Popup &popup){
 Engine e;e.lim=limits;e.input=input;e.popup=popup;e.clock.start();
 try{
  if(source.size()>limits.source)e.fail("source too large");
  e.lines=source.split('\n');
  for(int i=0;i<e.lines.size();++i)e.lines[i]=e.lines[i].trimmed();
  int start=0;while(start<e.lines.size()&&(e.lines[start].isEmpty()||e.lines[start].startsWith("~")))++start;
  if(start>=e.lines.size())throw std::runtime_error("Nothing to burrow, the file is empty");
  e.line=start;
  if(start>=e.lines.size()||!e.lines[start].startsWith("BURROW "))e.fail("expected BURROW header");
  QString title=e.lines[start].mid(7).trimmed();
  if(!title.startsWith('"'))e.fail("BURROW name must be a string");
  e.eval(title);e.block(start+1,e.lines.size());
 }catch(const std::exception &error){e.result.error=QString::fromUtf8(error.what());}
 return e.result;
}
}
