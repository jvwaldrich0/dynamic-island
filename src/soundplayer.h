#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <qqmlintegration.h>

// Plays one of the island's own sound files through PipeWire's pw-play.
class SoundPlayer : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // Plays a short sound at volume 0..100. A file: URL is played as is; a plain name is looked up in
    // waldrich-island/ under the data folders (~/.local/share, /usr/share). False when the file isn't
    // there or the last one is still sounding, unless this one is to take its place.
    Q_INVOKABLE bool chime(const QString &file, int volume, bool replace = false);

private:
    static QString find(const QString &file);
    QPointer<QProcess> m_chime;
};
