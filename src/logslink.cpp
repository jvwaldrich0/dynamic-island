#include "logslink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <algorithm>

LogsLink::LogsLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Logs"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &LogsLink::fetch);
    // Ended by accident it is back in a second, and what it said still holds.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (!appInstalled())
            take({});
    });
    if (appInstalled())
        fetch();
}

bool LogsLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

void LogsLink::take(const QVariantList &failures)
{
    if (failures == m_failures)
        return;
    m_failures = failures;
    Q_EMIT changed();
}

int LogsLink::fresh() const
{
    return int(std::count_if(m_failures.cbegin(), m_failures.cend(), [](const QVariant &v) {
        const QVariantMap one = v.toMap();
        return !one.value(QStringLiteral("old")).toBool() && !one.value(QStringLiteral("seen")).toBool();
    }));
}

void LogsLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Logs"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        if (!reply.isError())
            take(QJsonDocument::fromJson(reply.value().toUtf8()).object().value(QStringLiteral("failures")).toArray().toVariantList());
        else if (!appInstalled())
            take({});
    });
}

void LogsLink::call(const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Logs"), m_app, method);
    message.setArguments(arguments);
    QDBusConnection::sessionBus().asyncCall(message);
}

void LogsLink::open(bool user, const QString &unit)
{
    call(QStringLiteral("Open"), {user, unit});
}

void LogsLink::forget()
{
    call(QStringLiteral("Forget"));
}
