// SPDX-License-Identifier: Apache-2.0
#include "window.h"
#include <cstdio>
#include <chrono>
#ifdef Q_OS_UNIX
#include <sys/resource.h>
#include <unistd.h>
#endif
static double nowMs(){return std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now().time_since_epoch()).count();}
static qint64 rss(bool peak){
#ifdef Q_OS_LINUX
 if(peak){struct rusage r;getrusage(RUSAGE_SELF,&r);return r.ru_maxrss;}
 QFile f("/proc/self/statm");if(f.open(QIODevice::ReadOnly)){QList<QByteArray> n=f.readAll().simplified().split(' ');if(n.size()>1)return n[1].toLongLong()*sysconf(_SC_PAGESIZE)/1024;}
#else
 Q_UNUSED(peak);
#endif
 return -1;
}
class BenchmarkHarness:public QObject{
 Window &w;QString root;bool painted;double start;
 void row(const QString &scenario,const QString &format,int bytes,double value,const char *unit="ms"){
  std::printf("%s,%s,%d,%.6f,%s\n",qPrintable(scenario),qPrintable(format),bytes,value,unit);std::fflush(stdout);
 }
 void run(){
  row("idle_rss","none",0,rss(false),"KiB");
  foreach(QString format,QStringList()<<"utf8"<<"utf16"<<"crlf"){
   foreach(int size,QList<int>()<<1<<15){
    if(!qgetenv("BP_BENCH_FORMAT").isEmpty() && (format!=QString::fromLatin1(qgetenv("BP_BENCH_FORMAT")) || size!=qgetenv("BP_BENCH_SIZE").toInt()))continue;
    QString fixture=root+"/"+format+"_"+QString::number(size)+".txt";
    QFile file(fixture);if(!file.open(QIODevice::ReadOnly))qFatal("Missing fixture");
    QByteArray bytes=file.readAll();QString error;bp::Document d;
    double t=nowMs();for(int j=0;j<3;++j)if(!bp::decode(bytes,d,&error))qFatal("%s",qPrintable(error));
    row("decode",format,bytes.size(),(nowMs()-t)/3);
    w.edit->document()->setModified(false);
    t=nowMs();if(!w.open(fixture))qFatal("Open failed");QCoreApplication::processEvents();row("open",format,bytes.size(),nowMs()-t);
    w.cur->doc.path=root+"/native-output.txt";t=nowMs();if(!w.save(false,true))qFatal("Save failed");
    while(w.cur->saveWorker){QCoreApplication::processEvents();QThread::msleep(1);}
    if(!w.lastSaveOk)qFatal("Asynchronous save failed");
    row("save_ui",format,bytes.size(),w.lastSaveUiMs);
    row("save",format,bytes.size(),w.lastSaveTotalMs);
    row("save_peak_rss",format,bytes.size(),rss(true),"KiB");
    QFile output(w.cur->doc.path);if(!output.open(QIODevice::ReadOnly))qFatal("Output unavailable");QByteArray saved=output.readAll();if(saved!=bytes){int at=0;while(at<qMin(saved.size(),bytes.size())&&saved[at]==bytes[at])++at;qFatal("Roundtrip mismatch %s size %d at %d saved %s original %s",qPrintable(format),int(bytes.size()),at,saved.mid(at,16).toHex().constData(),bytes.mid(at,16).toHex().constData());}output.close();
    w.edit->moveCursor(QTextCursor::Start);w.query->setText("needle");w.caseSensitive->setChecked(true);w.regex->setChecked(false);
    t=nowMs();if(!w.find())qFatal("Find failed");row("find",format,bytes.size(),nowMs()-t);
    w.replacement->setText("thread");int expected=d.text.count("needle");
    t=nowMs();w.replaceAll();QCoreApplication::processEvents();row("replace_all",format,bytes.size(),nowMs()-t);
    if(w.edit->toPlainText().count("needle")||w.edit->toPlainText().count("thread")!=expected)qFatal("Replace mismatch");
    row("loaded_rss",format,bytes.size(),rss(false),"KiB");row("peak_rss",format,bytes.size(),rss(true),"KiB");
    w.edit->document()->setModified(false);w.newDocument();
   }
  }
  w.recoveryTimer.stop();qApp->quit();
 }
public:
 BenchmarkHarness(Window &win,const QString &r,double s):w(win),root(r),painted(false),start(s){}
 bool eventFilter(QObject *o,QEvent *e){
  if(!painted&&e->type()==QEvent::Paint&&o==w.edit->viewport()){
   painted=true;QTimer::singleShot(0,this,[this](){row("startup_first_paint","none",0,nowMs()-start);QTimer::singleShot(100,this,[this](){run();});});
  }return false;
 }
};
int main(int argc,char **argv){
 double start=qgetenv("BP_BENCH_START_MS").toDouble();if(start<=0)start=nowMs();
 QApplication app(argc,argv);app.setOrganizationName("BunnyPadBenchmark");app.setApplicationName("BunnyPadBenchmark");
 if(argc<2)return 2;
 Window w;BenchmarkHarness bench(w,QString::fromLocal8Bit(argv[1]),start);app.installEventFilter(&bench);w.show();
 QTimer::singleShot(180000,&app,SLOT(quit()));return app.exec();
}
