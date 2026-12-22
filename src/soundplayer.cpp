#include "soundplayer.h"

#include <QFileInfo>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>

QString SoundPlayer::find(const QString &file)
{
    const QString path = file.startsWith(QLatin1String("file:"))
        ? QUrl(file).toLocalFile()
        : QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("dynamic-island/") + file);
    return QFileInfo(path).isFile() ? path : QString();
}

bool SoundPlayer::chime(const QString &file, int volume)
{
    const QString path = find(file);
    if (m_chime || path.isEmpty() || volume <= 0)
        return false;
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

bool SoundPlayer::play(const QString &file)
{
    if (m_process)
        return false;
    const QString path = find(file);
    if (path.isEmpty())
        return false;
    auto *process = new QProcess(this);
    m_process = process;
    connect(process, &QProcess::finished, this, [this, process](int exitCode, QProcess::ExitStatus status) {
        process->deleteLater();
        if (m_process != process)
            return;
        m_process = nullptr;
        Q_EMIT playingChanged();
        Q_EMIT finished(status == QProcess::NormalExit && exitCode == 0);
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        process->deleteLater();
        if (m_process != process)
            return;
        m_process = nullptr;
        Q_EMIT playingChanged();
        Q_EMIT finished(false);
    });
    process->start(QStringLiteral("pw-play"), {path});
    Q_EMIT playingChanged();
    // False when pw-play couldn't start at all: errorOccurred has already run.
    return m_process != nullptr;
}

void SoundPlayer::stop()
{
    QProcess *process = m_process;
    if (!process)
        return;
    m_process = nullptr;
    process->kill();
    Q_EMIT playingChanged();
}
