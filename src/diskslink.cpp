#include "diskslink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

DisksLink::DisksLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Disks"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &DisksLink::fetch);
    // Ended by accident it is back in a second, and what it said still holds.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (!appInstalled())
            take({}, false);
    });
    // Until it answers, it is taken to tell: at sign-in both would, otherwise.
    m_notices = appInstalled();
    if (m_notices)
        fetch();
}

bool DisksLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

void DisksLink::take(const QVariantList &disks, bool notices)
{
    if (disks == m_disks && notices == m_notices)
        return;
    m_disks = disks;
    m_notices = notices;
    Q_EMIT changed();
}

void DisksLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Disks"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        if (!reply.isError()) {
            const QJsonObject state = QJsonDocument::fromJson(reply.value().toUtf8()).object();
            take(state.value(QStringLiteral("disks")).toArray().toVariantList(), state.value(QStringLiteral("notices")).toBool());
        } else {
            take(appInstalled() ? m_disks : QVariantList(), false);
        }
    });
}

void DisksLink::call(const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Disks"), m_app, method);
    message.setArguments(arguments);
    QDBusConnection::sessionBus().asyncCall(message);
}

void DisksLink::open(const QString &path)
{
    call(QStringLiteral("Open"), {path});
}

void DisksLink::look()
{
    call(QStringLiteral("Look"));
}
