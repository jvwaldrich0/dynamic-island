#include "soundplayer.h"

#include <QFileInfo>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>

QString SoundPlayer::find(const QString &file)
{
    const QString path = file.startsWith(QLatin1String("file:"))
        ? QUrl(file).toLocalFile()
        : QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("waldrich-island/") + file);
    return QFileInfo(path).isFile() ? path : QString();
}

bool SoundPlayer::chime(const QString &file, int volume, bool replace)
{
    const QString path = find(file);
    if ((m_chime && !replace) || path.isEmpty() || volume <= 0)
        return false;
    if (m_chime)
        m_chime->terminate();
    auto *process = new QProcess(this);
    m_chime = process;
    connect(process, &QProcess::finished, process, &QObject::deleteLater);
    connect(process, &QProcess::errorOccurred, process, [process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            process->deleteLater();
    });
    process->start(QStringLiteral("pw-play"), {QStringLiteral("--volume"), QString::number(std::min(volume, 100) / 100.0, 'f', 2), path});
    return true;
}
