#include "storelink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonDocument>
#include <QJsonObject>

StoreLink::StoreLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Store"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &StoreLink::fetch);
    // Ended by accident it is back in a second, and what it said still holds.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (!appInstalled())
            take({});
    });
    if (appInstalled())
        fetch();
}

bool StoreLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

void StoreLink::take(const QVariantMap &state)
{
    if (state == m_state)
        return;
    m_state = state;
    Q_EMIT changed();
}

void StoreLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Store"), m_app, QStringLiteral("State"));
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
        QVariantMap out;
        for (const char *name : {"count", "packages", "apps", "firmware"})
            out[QLatin1String(name)] = all.value(QLatin1String(name)).toInt();
        out[QStringLiteral("checking")] = all.value(QStringLiteral("checking")).toBool();
        out[QStringLiteral("problem")] = all.value(QStringLiteral("problem")).toString();
        out[QStringLiteral("active")] = job.value(QStringLiteral("active")).toBool();
        out[QStringLiteral("asking")] = job.value(QStringLiteral("asking")).toBool();
        out[QStringLiteral("title")] = all.value(QStringLiteral("title")).toString();
        out[QStringLiteral("percent")] = all.value(QStringLiteral("percent"), -1).toInt();
        out[QStringLiteral("restart")] = !all.value(QStringLiteral("restart")).toList().isEmpty() || job.value(QStringLiteral("restart")).toBool();
        take(out);
    });
}

void StoreLink::call(const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Store"), m_app, method);
    message.setArguments(arguments);
    QDBusConnection::sessionBus().asyncCall(message);
}

void StoreLink::open(const QString &page)
{
    call(QStringLiteral("Open"), {page});
}

void StoreLink::look()
{
    call(QStringLiteral("Check"), {false});
}
