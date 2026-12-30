#pragma once

#include <QObject>
#include <QString>
#include <qqmlintegration.h>

// Opens an image that an alert is about: a finished download, or a screenshot that was just saved.
class ImageOpener : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // The file:// URL of a path or URL when it is an image that is there, on this computer; empty for all else.
    // The kind comes from the name: nothing of the file is read here.
    Q_INVOKABLE static QString image(const QString &file);

    // In Waldrich Images when it is installed, else in the app that opens images. False when it isn't an image.
    Q_INVOKABLE static bool open(const QString &file);
};
