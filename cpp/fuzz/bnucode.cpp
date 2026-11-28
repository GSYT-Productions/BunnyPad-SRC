// SPDX-License-Identifier: Apache-2.0
#include "plugins/bnucode/interpreter.h"
#include <cstdint>
#include <cstdlib>
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data,size_t size){
 if(size>65536)return 0;
 bnu::Limits limits;limits.steps=5000;limits.milliseconds=25;limits.source=65536;
 int prompts=0;
 bnu::Result result=bnu::run(QString::fromUtf8(reinterpret_cast<const char*>(data),int(size)),
  [&](const QString &,QString &out){out="input";return ++prompts<=4;},limits);
 if(result.steps>limits.steps+1||result.output.size()>limits.output)std::abort();
 return 0;
}
