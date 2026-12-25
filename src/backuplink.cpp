#include "backuplink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonDocument>
#include <QJsonObject>

BackupLink::BackupLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Backup"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &BackupLink::fetch);
    // Ended by accident, what it said of the last backup still holds, but it is at no work any more.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        QVariantMap left = appInstalled() ? m_state : QVariantMap();
        if (!left.isEmpty()) {
            left[QStringLiteral("kind")] = QString();
            left[QStringLiteral("percent")] = -1;
        }
        take(left);
    });
    if (appInstalled())
        fetch();
}

bool BackupLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

void BackupLink::take(const QVariantMap &state)
{
    if (state == m_state)
        return;
    m_state = state;
    Q_EMIT changed();
}

void BackupLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Backup"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        if (reply.isError()) {
            if (!appInstalled())
                take({});
            return;
        }
        const QVariantMap all = QJsonDocument::fromJson(reply.value().toUtf8()).object().toVariantMap();
        if (all.isEmpty())
            return take({});
        const QVariantMap job = all.value(QStringLiteral("job")).toMap();
        const auto number = [](const QVariantMap &from, const char *name) { return from.value(QLatin1String(name)).toDouble(); };
        QVariantMap out;
        for (const char *name : {"made", "late"})
            out[QLatin1String(name)] = all.value(QLatin1String(name)).toBool();
        out[QStringLiteral("good")] = number(all, "good");
        for (const char *name : {"target", "say", "waitsSay"})
            out[QLatin1String(name)] = all.value(QLatin1String(name)).toString();
        out[QStringLiteral("percent")] = all.value(QStringLiteral("percent"), -1).toInt();
        out[QStringLiteral("kind")] = job.value(QStringLiteral("kind")).toString();
        for (const char *name : {"bytes", "total"})
            out[QLatin1String(name)] = number(job, name);
        take(out);
    });
}

void BackupLink::call(const QString &name, const QString &path, const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(name, path, name, method);
    message.setArguments(arguments);
    QDBusConnection::sessionBus().asyncCall(message);
}

void BackupLink::open(const QString &page)
{
    call(m_app + QStringLiteral(".Window"), QStringLiteral("/Window"), QStringLiteral("Show"), {page});
}

void BackupLink::backup()
{
    call(m_app, QStringLiteral("/Backup"), QStringLiteral("Backup"));
}

void BackupLink::stop()
{
    call(m_app, QStringLiteral("/Backup"), QStringLiteral("Stop"));
}
