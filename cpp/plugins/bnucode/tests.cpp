// SPDX-License-Identifier: Apache-2.0
#include "interpreter.h"
#include <QtTest>
class BnuTests:public QObject {
 Q_OBJECT
private slots:
 void lumenovania(){
  bnu::Result r=bnu::run("BURROW \"lumenovania\"\nCARROT song = \"LUMENOVANIA\"\nTHUMP song + \" :: chara's theme\"\nHOP reset FROM 1 TO 3\nTHUMP \"*knife swarm*\"\nLANDED\nBINKY\nFLOP");
  QVERIFY2(r.error.isEmpty(),qPrintable(r.error));
  QCOMPARE(r.output,QString("LUMENOVANIA :: chara's theme\n*knife swarm*\n*knife swarm*\n*knife swarm*\n(\\_/) hop!\n"));
 }
 void emptyDocument(){
  QStringList docs;docs<<""<<"   \n\n"<<"~ only a comment";
  foreach(QString d,docs){auto r=bnu::run(d);QCOMPARE(r.error,QString("Nothing to burrow, the file is empty"));}
  auto r=bnu::run("THUMP 1");QCOMPARE(r.error,QString("Line 1: expected BURROW header"));
 }
 void popup(){
  QList<QPair<QString,QString> > seen;
  auto pop=[&seen](const QString &a,const QString &b){seen<<qMakePair(a,b);};
  auto r=bnu::run("BURROW \"x\"\nCARROT n = 2\nPOPUP \"Hi \" + \"bun\" \"n is \" + n\nPOPUP \"two\" \"b\"",bnu::Input(),bnu::Limits(),pop);
  QVERIFY2(r.error.isEmpty(),qPrintable(r.error));QCOMPARE(seen.size(),2);QCOMPARE(seen[0].first,QString("Hi bun"));QCOMPARE(seen[0].second,QString("n is 2"));
  seen.clear();
  r=bnu::run("BURROW \"x\"\nHOP i FROM 1 TO 10\nPOPUP \"t\" \"m\"\nLANDED",bnu::Input(),bnu::Limits(),pop);
  QCOMPARE(seen.size(),3);QVERIFY(r.error.contains("too many popups"));
  r=bnu::run("BURROW \"x\"\nPOPUP \"only title\"",bnu::Input(),bnu::Limits(),pop);QVERIFY(!r.error.isEmpty());
  seen.clear();QString big(5000,'a');
  r=bnu::run("BURROW \"x\"\nCARROT s = \""+big+"\"\nPOPUP s s",bnu::Input(),bnu::Limits(),pop);
  QCOMPARE(seen[0].first.size(),80);QCOMPARE(seen[0].second.size(),1000);
  r=bnu::run("BURROW \"x\"\nPOPUP \"a\" \"b\"");QCOMPARE(r.output,QString("[popup] a: b\n"));
 }
 void chaosExample(){
  QFile f(QString(BNU_EXAMPLES_DIR)+"/chaos.bnu");QVERIFY(f.open(QIODevice::ReadOnly));
  QStringList pops;QStringList answers;answers<<"Chara"<<"sad";int ai=0;
  auto r=bnu::run(QString::fromUtf8(f.readAll()),[&](const QString &,QString &v){v=answers[ai++];return true;},bnu::Limits(),[&](const QString &a,const QString &b){pops<<a+"|"+b;});
  QVERIFY2(r.error.isEmpty(),qPrintable(r.error));QCOMPARE(pops.size(),3);
  QVERIFY(r.output.contains("primes: 2 3 5 7 11 13 17 19 23 "));QVERIFY(r.output.contains("fibonacci: 0 1 1 2 3 5 8 13 21 34 55 89 "));
  QVERIFY(r.output.contains("boss hit 3"));QVERIFY(!r.output.contains("never printed"));QVERIFY(r.output.contains("have a carrot hug"));
  qInfo("chaos steps %d",r.steps);
 }
 void arithmetic(){auto r=bnu::run("BURROW \"x\"\nTHUMP -2 + 3 * (4 + 1)\nTHUMP \"x\" + 2\nTHUMP 4 >= 3\nTHUMP \"a\" < \"b\"");QVERIFY(r.error.isEmpty());QCOMPARE(r.output,QString("13\nx2\n1\n1\n"));}
 void branches(){auto r=bnu::run("BURROW \"x\"\nCARROT x = 0\nSNIFF x\nFOUND? THUMP \"bad\"\nNOPE?\nSNIFF 1\nFOUND? THUMP \"yes\"\nUNSNIFF\nUNSNIFF");QVERIFY2(r.error.isEmpty(),qPrintable(r.error));QCOMPARE(r.output,QString("yes\n"));}
 void loops(){auto r=bnu::run("BURROW \"x\"\nHOP i FROM 2 TO 1\nHOP j FROM 1 TO 2\nTHUMP i * j\nLANDED\nLANDED");QVERIFY(r.error.isEmpty());QCOMPARE(r.output,QString("2\n4\n1\n2\n"));}
 void stop(){auto r=bnu::run("BURROW \"x\"\nHOP i FROM 1 TO 3\nFLOP\nLANDED\nTHUMP 7");QVERIFY(r.error.isEmpty());QVERIFY(r.output.isEmpty());}
 void input(){auto r=bnu::run("BURROW \"x\"\nNIBBLE name\nTHUMP name",[](const QString &name,QString &out){if(name!="name")return false;out="bun";return true;});QVERIFY(r.error.isEmpty());QCOMPARE(r.output,QString("bun\n"));QVERIFY(!bnu::run("BURROW \"x\"\nNIBBLE x").error.isEmpty());}
 void bad_data(){
  QTest::addColumn<QString>("statement");
  QStringList bad;bad<<"THUMP 1/0"<<"THUMP missing"<<"THUMP (1"<<"THUMP \"oops"<<"THUMP \"x\" - 1"<<"CARROT 1x = 1"<<"HOP i FROM 1 TO 3"<<"SNIFF 1\nFOUND?\nLANDED"<<"SNIFF 1\nTHUMP 1\nUNSNIFF"<<"THUMP 1 < \"x\""<<"SYSTEM \"no\""<<"THUMP \"a\\q\""<<"THUMP 1 2";
  for(int i=0;i<bad.size();++i)QTest::newRow(qPrintable(QString::number(i)))<<bad[i];
 }
 void bad(){QFETCH(QString,statement);QVERIFY(!bnu::run("BURROW \"x\"\n"+statement).error.isEmpty());}
 void limits(){
  bnu::Limits l;l.steps=100;QVERIFY(!bnu::run("BURROW \"x\"\nHOP i FROM 1 TO 1000000000\nBINKY\nLANDED",bnu::Input(),l).error.isEmpty());
  l=bnu::Limits();l.output=3;QVERIFY(!bnu::run("BURROW \"x\"\nTHUMP \"abcd\"",bnu::Input(),l).error.isEmpty());
  l=bnu::Limits();l.variables=1;QVERIFY(!bnu::run("BURROW \"x\"\nCARROT x = 1\nCARROT y = 2",bnu::Input(),l).error.isEmpty());
  l=bnu::Limits();l.string=2;QVERIFY(!bnu::run("BURROW \"x\"\nTHUMP \"ab\" + \"cd\"",bnu::Input(),l).error.isEmpty());
  l=bnu::Limits();l.source=4;QVERIFY(!bnu::run("BURROW \"x\"",bnu::Input(),l).error.isEmpty());
  QVERIFY(!bnu::run("BURROW \"x\"\nTHUMP "+QString(100,'(')+"1"+QString(100,')')).error.isEmpty());
  QString nested="BURROW \"x\"\n";for(int i=0;i<100;++i)nested+="HOP i FROM 1 TO 1\n";QVERIFY(!bnu::run(nested).error.isEmpty());
  l=bnu::Limits();l.milliseconds=-1;QVERIFY(!bnu::run("BURROW \"x\"",bnu::Input(),l).error.isEmpty());
 }
 void escapes(){auto r=bnu::run("~ comment\nBURROW \"x\"\nTHUMP \"a\\n\\t\\\\\\\"\"");QVERIFY2(r.error.isEmpty(),qPrintable(r.error));QCOMPARE(r.output,QString("a\n\t\\\"\n"));}
};
QTEST_GUILESS_MAIN(BnuTests)
#include "tests.moc"
