#include "firewalllink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>

FirewallLink::FirewallLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Firewall"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &FirewallLink::fetch);
    // The rules stay as they are, but nobody tells about them any more.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] { take({}); });
    if (bus.interface()->isServiceRegistered(m_app) || bus.interface()->activatableServiceNames().value().contains(m_app))
        fetch();
}

void FirewallLink::take(const QVariantMap &state)
{
    if (state == m_state)
        return;
    m_state = state;
    Q_EMIT changed();
}

void FirewallLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Firewall"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        const QJsonObject all = reply.isError() ? QJsonObject() : QJsonDocument::fromJson(reply.value().toUtf8()).object();
        if (!all.value(QLatin1String("known")).toBool()) // it only just started
            return take({});
        QVariantMap out;
        for (const char *name : {"installed", "answers", "set", "on", "works"})
            out[QLatin1String(name)] = all.value(QLatin1String(name)).toBool();
        out[QStringLiteral("said")] = all.value(QLatin1String("said")).toString().left(400);
        const auto trial = all.value(QLatin1String("trial")).toObject();
        const double left = trial.value(QLatin1String("left")).toDouble();
        // To the second: the same trial, told twice, is the same.
        out[QStringLiteral("until")] = left > 0 ? qRound64((QDateTime::currentMSecsSinceEpoch() + left) / 1000) * 1000.0 : 0.0;
        out[QStringLiteral("mine")] = trial.value(QLatin1String("mine")).toBool();
        if (const auto blocked = all.value(QLatin1String("blocked")).toObject(); !blocked.isEmpty())
            out[QStringLiteral("blocked")] = QVariantMap{{QStringLiteral("port"), blocked.value(QLatin1String("port")).toInt()},
                                                         {QStringLiteral("service"), blocked.value(QLatin1String("service")).toString().left(60)},
                                                         {QStringLiteral("from"), blocked.value(QLatin1String("from")).toString().left(60)},
                                                         {QStringLiteral("at"), blocked.value(QLatin1String("at")).toDouble()}};
        take(out);
    });
}

void FirewallLink::ask(const char *method, const QVariantList &arguments)
{
    if (m_asking)
        return;
    m_asking = true;
    Q_EMIT changed();
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Firewall"), m_app, QLatin1String(method));
    message.setArguments(arguments);
    // A person types a password meanwhile.
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 600000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        m_asking = false;
        Q_EMIT changed();
        // What goes wrong, its service says in a notice.
        if (!reply.isError() && reply.value() == QLatin1String("window"))
            open(QStringLiteral("firewall"));
    });
}

void FirewallLink::turn(bool on) { ask("Turn", {on}); }
void FirewallLink::keep() { ask("Keep", {}); }
void FirewallLink::undo() { ask("Undo", {}); }

void FirewallLink::open(const QString &page)
{
    const QString window = m_app + QStringLiteral(".Window");
    auto message = QDBusMessage::createMethodCall(window, QStringLiteral("/Window"), window, QStringLiteral("Show"));
    message << page;
    QDBusConnection::sessionBus().asyncCall(message);
}
