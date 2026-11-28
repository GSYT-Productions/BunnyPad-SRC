// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The BunnyPad Contributors
#include "core.h"
#include <stdexcept>
namespace bp { namespace {
struct Bytes {
 const QByteArray &b; bool le; mutable quint64 remaining;
 Bytes(const QByteArray &x):b(x),le(true),remaining(2000000){}
 void spend(quint64 n=1)const{
  if(n>remaining)throw std::runtime_error("scan budget");
  remaining-=n;
 }
 void range(quint64 o,quint64 n)const{
  if(o>quint64(b.size())||n>quint64(b.size())-o)throw std::runtime_error("bounds");
 }
 quint64 num(quint64 o,int n)const {
  spend();range(o,quint64(n));
  quint64 v=0;for(int i=0;i<n;++i)v|=quint64(quint8(b[int(o)+i]))<<(8*(le?i:n-1-i));return v;
 }
 QByteArray str(quint64 o,quint64 limit=4096)const {
  if(o>=quint64(b.size()))throw std::runtime_error("string");
  limit=qMin(limit,quint64(4096));
  QByteArray s;for(quint64 i=o;i<quint64(b.size())&&i-o<limit;++i){spend();char c=b[int(i)];if(!c)return s;s+=c;}
  throw std::runtime_error("unterminated");
 }
};
void flag(Scan &s,const QByteArray &raw){
 // Deduplicate as we go, not after attacker-controlled nested tables.
 if(s.flags.size()>=128)throw std::runtime_error("flag budget");
 QStringList found;
 QByteArray n=raw.toLower();
 if(n.contains("ws2_32")||n.contains("wininet")||n.contains("winhttp")||n=="socket"||n=="connect"||n=="getaddrinfo")found<<"Network access: "+QString::fromLatin1(raw);
 if(n.contains("createprocess")||n.contains("shellexecute")||n=="system"||n.startsWith("exec")||n=="popen"||n=="fork")found<<"Process execution: "+QString::fromLatin1(raw);
 if(n.startsWith("regopen")||n.startsWith("regset")||n.startsWith("regcreate")||n.startsWith("regdelete"))found<<"Registry access: "+QString::fromLatin1(raw);
 if(n.contains("writeprocessmemory")||n.contains("createremotethread")||n=="ptrace")found<<"Process injection: "+QString::fromLatin1(raw);
 if(n.contains("loadlibrary")||n=="dlopen"||n=="dlsym")found<<"Dynamic library loading: "+QString::fromLatin1(raw);
 foreach(const QString &message,found)if(!s.flags.contains(message))s.flags<<message;
}
}
Scan scanBinary(const QByteArray &b){
 Scan s;Bytes r(b);
 try{
 if(b.size()>128*1024*1024)throw std::runtime_error("file size");
 if(b.startsWith("MZ")){
  s.format="PE";quint64 pe=r.num(0x3c,4);
  if(r.num(pe,4)!=0x4550)throw std::runtime_error("PE signature");
  int count=int(r.num(pe+6,2));quint64 opt=pe+24;int os=int(r.num(pe+20,2));
  quint64 magic=r.num(opt,2);bool wide=magic==0x20b;
  if(!wide&&magic!=0x10b)throw std::runtime_error("optional header");
  quint64 table=opt+os;if(!count)throw std::runtime_error("sections");r.range(table,quint64(count)*40);
  auto offset=[&](quint64 va)->quint64{
   if(va<r.num(opt+60,4)) {r.num(va,1);return va;}
   for(int i=0;i<count;++i){quint64 sec=table+i*40,start=r.num(sec+12,4),size=r.num(sec+16,4);
    if(va>=start&&va-start<size){quint64 o=r.num(sec+20,4)+(va-start);r.num(o,1);return o;}}
   throw std::runtime_error("RVA");
  };
  quint64 dd=opt+(wide?112:96);if(dd+16>opt+os)throw std::runtime_error("data directories");
  quint64 imp=r.num(dd+8,4),extent=r.num(dd+12,4);
  if(imp){
   quint64 d=offset(imp);bool end=false;
   for(quint64 k=0;k<extent/20&&k<65536;++k){
    quint64 v=d+k*20,oft=r.num(v,4),name=r.num(v+12,4),ft=r.num(v+16,4);
    if(!oft&&!name&&!ft){end=true;break;}
    flag(s,r.str(offset(name)));quint64 thunk=offset(oft?oft:ft);bool te=false;
    for(int j=0;j<65536;++j){quint64 a=r.num(thunk+quint64(j)*(wide?8:4),wide?8:4);
     if(!a){te=true;break;}if(!(a&(quint64(1)<<(wide?63:31))))flag(s,r.str(offset(a)+2));
    }if(!te)throw std::runtime_error("thunk");
   }if(!end)throw std::runtime_error("imports");
  }
  // Delay imports are not resolved by this heuristic parser; disclose coverage.
  if(dd+14*8<=opt+os&&r.num(dd+13*8,4))s.flags<<"Delay imports present; not scanned.";
  s.valid=true;
 }else if(b.startsWith(QByteArray("\x7f""ELF",4))){
  s.format="ELF";int cls=int(r.num(4,1)),data=int(r.num(5,1));if((cls!=1&&cls!=2)||(data!=1&&data!=2))throw std::runtime_error("ELF class");
  r.le=data==1;bool w=cls==2;quint64 sh=r.num(w?40:32,w?8:4),esz=r.num(w?58:46,2),cnt=r.num(w?60:48,2);
  if(!cnt||esz<quint64(w?64:40))throw std::runtime_error("No supported section table");
  r.range(sh,cnt*esz);
  for(quint64 i=0;i<cnt;++i){
   quint64 h=sh+i*esz;if(r.num(h+4,4)!=11)continue; // SHT_DYNSYM
   quint64 off=r.num(h+(w?24:16),w?8:4),size=r.num(h+(w?32:20),w?8:4),link=r.num(h+(w?40:24),4),ent=r.num(h+(w?56:36),w?8:4);
   if(link>=cnt||ent<quint64(w?24:16)||size/ent>1000000)throw std::runtime_error("dynsym");
   r.range(off,size);
   quint64 st=sh+link*esz,so=r.num(st+(w?24:16),w?8:4),ss=r.num(st+(w?32:20),w?8:4);
   r.range(so,ss);
   for(quint64 j=0;j<size/ent;++j){quint64 sym=off+j*ent,n=r.num(sym,4);r.num(sym+ent-1,1);
    if(n>=ss)throw std::runtime_error("dynstr");
    if(n)flag(s,r.str(so+n,ss-n));}
  }s.valid=true;
 }else s.flags<<"Unknown file format; imports could not be scanned.";
 }catch(const std::exception &){s.valid=false;s.flags<<"Malformed or unsupported binary; scan incomplete.";}
 s.flags.removeDuplicates();return s;
}
}
