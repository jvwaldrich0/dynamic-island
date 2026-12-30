#pragma once

#include <QObject>
#include <QStringList>
#include <qqmlintegration.h>

// Hands files of the shelf over to Waldrich Convert, when it is installed.
class Converter : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // Those of these file:// URLs that it can convert, as paths. It installs its list of types with its entry in Dolphin's
    // menu. The kind comes from the name: nothing of the file is read here.
    Q_INVOKABLE static QStringList convertible(const QStringList &urls);

    // Opens it with these. False when there is nothing for it to convert.
    Q_INVOKABLE static bool open(const QStringList &urls);
};
