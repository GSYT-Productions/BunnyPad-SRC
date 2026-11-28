// SPDX-License-Identifier: Apache-2.0
#include "core.h"
#include <cstdint>
#include <cstdlib>
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data,size_t size){
 if(size>1024*1024)return 0;
 QList<bp::SessionEntry> entries;bp::SessionEntry sentinel;sentinel.document.text="unchanged";entries<<sentinel;
 int active=123;QString error;
 bool ok=bp::parseSessions(QByteArray(reinterpret_cast<const char*>(data),int(size)),entries,active,&error);
 if(!ok){
  if(entries.size()!=1||entries[0].document.text!="unchanged"||active!=123)std::abort();
 }else{
  if(entries.isEmpty()||entries.size()>bp::MaxSessionDocuments||active<0||active>=entries.size())std::abort();
  qint64 total=0;
  foreach(const bp::SessionEntry &entry,entries){
   total+=entry.document.text.size();
   if(entry.document.text.size()>bp::MaxBytes||entry.document.path.contains(QChar(0)))std::abort();
  }
  if(total>bp::MaxSessionChars)std::abort();
 }
 return 0;
}
