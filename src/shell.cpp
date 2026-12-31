#include "shell.h"

#include <KIO/ApplicationLauncherJob>
#include <KService>
#include <KWindowSystem>
#include <QDBusConnection>

namespace
{
KService::Ptr dock()
{
    return KService::serviceByDesktopName(QStringLiteral("lu.waldrich.dock"));
}
}

Shell::Shell(QObject *parent)
    : QObject(parent)
{
    QDBusConnection::sessionBus().registerObject(QString::fromLatin1(kPath), this, QDBusConnection::ExportScriptableContents);
}

bool Shell::hasDock()
{
    return dock();
}

void Shell::openDockSettings()
{
    // A second dock asks the one that runs for its settings and leaves.
    if (const KService::Ptr service = dock())
        (new KIO::ApplicationLauncherJob(service))->start();
}

void Shell::setReserved(const QString &screen, int height)
{
    if (screen == m_screen && height == m_height)
        return;
    m_screen = screen;
    m_height = height;
    Q_EMIT reservedChanged(screen, height);
}

void Shell::showSettings(const QString &token)
{
    if (!token.isEmpty())
        KWindowSystem::setCurrentXdgActivationToken(token);
    Q_EMIT settingsRequested();
}
