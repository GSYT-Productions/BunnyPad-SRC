// SPDX-License-Identifier: Apache-2.0
#pragma once
#include <QString>
#include <QStringList>
#include <functional>
namespace bnu {
struct Limits {
 int steps=50000, milliseconds=250, source=262144, string=65536;
 int output=262144, variables=256, nesting=32, popups=3, popupTitle=80, popupText=1000;
};
struct Result { QString output,error; int steps=0; };
typedef std::function<bool(const QString &,QString &)> Input;
typedef std::function<void(const QString &,const QString &)> Popup;
Result run(const QString &source,const Input &input=Input(),const Limits &limits=Limits(),const Popup &popup=Popup());
}
