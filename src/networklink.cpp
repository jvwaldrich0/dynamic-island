#include "networklink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

NetworkLink::NetworkLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Network"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &NetworkLink::fetch);
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] { take(m_installed, {}); });
    refresh();
    if (bus.interface()->isServiceRegistered(m_app))
        fetch();
}

void NetworkLink::refresh()
{
    auto *bus = QDBusConnection::sessionBus().interface();
    const QString window = m_app + QStringLiteral(".Window");
    take(bus && (bus->isServiceRegistered(window) || bus->activatableServiceNames().value().contains(window)), m_fresh);
}

void NetworkLink::take(bool installed, const QStringList &fresh)
{
    if (installed == m_installed && fresh == m_fresh)
        return;
    m_installed = installed;
    m_fresh = fresh;
    Q_EMIT changed();
}

void NetworkLink::fetch()
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Network"), m_app, QStringLiteral("State"));
    message.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        QStringList fresh;
        if (!reply.isError())
            for (const auto &one : QJsonDocument::fromJson(reply.value().toUtf8()).object().value(QLatin1String("fresh")).toArray())
                if (const QString text = one[QLatin1String("text")].toString(); !text.isEmpty() && fresh.size() < 50)
                    fresh << text.left(200);
        take(m_installed, fresh);
    });
}

void NetworkLink::open(const QString &page)
{
    const QString window = m_app + QStringLiteral(".Window");
    auto message = QDBusMessage::createMethodCall(window, QStringLiteral("/Window"), window, QStringLiteral("Show"));
    message << page;
    QDBusConnection::sessionBus().asyncCall(message);
}
