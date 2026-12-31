#include "appconfig.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>

namespace
{
const QString kUnit = QStringLiteral("waldrich-island.service");

bool systemctl(const QStringList &args)
{
    QProcess process;
    process.setStandardOutputFile(QProcess::nullDevice());
    process.setStandardErrorFile(QProcess::nullDevice());
    process.start(QStringLiteral("systemctl"), QStringList{QStringLiteral("--user")} + args);
    return process.waitForFinished(5000) && process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0;
}

// Its service brings it back after a crash. It needs a session that systemd knows of, as Plasma's is.
bool hasService()
{
    return !QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("systemd/user/") + kUnit).isEmpty()
        && systemctl({QStringLiteral("is-active"), QStringLiteral("graphical-session.target")});
}

bool serviceEnabled()
{
    const QFileInfo link(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/systemd/user/graphical-session.target.wants/") + kUnit);
    return link.isSymLink() || link.exists();
}
}

QString AppConfig::defaultPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/waldrich-island.conf");
}

QString AppConfig::autostartPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/autostart/waldrich-island.desktop");
}

AppConfig::AppConfig(QObject *parent)
    : AppConfig(defaultPath(), parent)
{
}

AppConfig::AppConfig(const QString &path, QObject *parent)
    : QObject(parent)
    , m_path(path)
{
    // Create it before the settings page can write to it, so it is never readable by others.
    QFile file(path);
    if (!file.exists() && file.open(QIODevice::WriteOnly))
        file.close();
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
}

bool AppConfig::autostart() const
{
    return QFile::exists(autostartPath()) || serviceEnabled();
}

void AppConfig::setAutostart(bool on)
{
    if (on == autostart())
        return;
    const QString entry = autostartPath();
    // One of the two, never both.
    if (!on) {
        if (serviceEnabled())
            systemctl({QStringLiteral("disable"), kUnit});
        QFile::remove(entry);
    } else if (!hasService() || !systemctl({QStringLiteral("enable"), kUnit})) {
        QDir().mkpath(QFileInfo(entry).path());
        QFile file(entry);
        if (!file.open(QIODevice::WriteOnly))
            return;
        file.write("[Desktop Entry]\nType=Application\nName=Island\nComment=Song and controls at the top of the screen\nExec=");
        file.write(QCoreApplication::applicationFilePath().toUtf8());
        file.write("\nIcon=media-playback-start\nTerminal=false\nX-KDE-autostart-after=panel\n");
    }
    Q_EMIT autostartChanged();
}
