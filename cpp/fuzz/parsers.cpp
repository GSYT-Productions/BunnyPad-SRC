// SPDX-License-Identifier: Apache-2.0
#include "core.h"
#include <cstdint>
#include <cstdlib>
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data,size_t size){
 if(size>65536)return 0;
 QByteArray bytes(reinterpret_cast<const char*>(data),int(size));QString error;
 bp::Scan scan=bp::scanBinary(bytes);
 if(scan.flags.size()>134)std::abort();
 QMap<QString,QString> strings;strings["sentinel"]="unchanged";
 if(!bp::parseTranslation(bytes,strings,&error)){
  if(strings.size()!=1||strings.value("sentinel")!="unchanged")std::abort();
 }else{
  if(strings.size()>4096)std::abort();
  for(auto i=strings.constBegin();i!=strings.constEnd();++i)
   if(i.key().size()>128||i.value().size()>16384)std::abort();
 }
 bp::validateQss(QString::fromUtf8(bytes),&error);
 bp::pluginManifestValid(QJsonDocument::fromJson(bytes).object());
 bp::Document document;document.text="unchanged";
 if(bp::decode(bytes,document,&error)){
  QByteArray encoded;
  if(bp::encode(document,encoded,&error)){
   bp::Document back;
   if(!bp::decode(encoded,back,&error)||back.text!=document.text)std::abort();
  }
 }else if(document.text!="unchanged")std::abort();
 return 0;
}
