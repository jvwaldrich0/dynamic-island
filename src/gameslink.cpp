#include "gameslink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <time.h>

GamesLink::GamesLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Games"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &GamesLink::fetch);
    // Whatever it held, Plasma has let go of. systemd starts it again when it ended by accident.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] { take({}); });
    if (appInstalled())
        fetch();
}

bool GamesLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

double GamesLink::clock()
{
    timespec now{};
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec * 1000.0 + now.tv_nsec / 1000000;
}

void GamesLink::take(const QVariantMap &state)
{
    if (state == m_state)
        return;
    m_state = state;
    Q_EMIT changed();
}

void GamesLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Games"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        const QJsonObject all = reply.isError() ? QJsonObject() : QJsonDocument::fromJson(reply.value().toUtf8()).object();
        if (all.isEmpty())
            return take({});
        // The names come from the launchers: always plain text.
        const auto games = [&all](const char *list, const char *time, double unit) {
            QVariantList out;
            for (const auto &one : all.value(QLatin1String(list)).toArray())
                if (const QString key = one[QLatin1String("key")].toString(); !key.isEmpty() && out.size() < 5)
                    out << QVariantMap{{QStringLiteral("key"), key}, {QStringLiteral("name"), one[QLatin1String("name")].toString().left(200)}, {QLatin1String(time), one[QLatin1String(time)].toDouble() * unit}};
            return out;
        };
        take({{QStringLiteral("running"), games("running", "from", 1)},
              {QStringLiteral("recent"), games("recent", "last", 1000)},
              {QStringLiteral("hold"), all.value(QLatin1String("hold")).toBool()},
              {QStringLiteral("holding"), all.value(QLatin1String("holding")).toBool()}});
    });
}

void GamesLink::start(const QString &key)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Games"), m_app, QStringLiteral("Start"));
    message << key << QString();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        if (const QString why = reply.isError() ? QStringLiteral("failed") : reply.value(); !why.isEmpty() && why != QLatin1String("running"))
            Q_EMIT refused(why);
    });
}

void GamesLink::hold(bool on)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Games"), m_app, QStringLiteral("Choose"));
    message << QStringLiteral("hold") << on;
    QDBusConnection::sessionBus().asyncCall(message);
}

void GamesLink::open(const QString &page)
{
    const QString window = m_app + QStringLiteral(".Window");
    auto message = QDBusMessage::createMethodCall(window, QStringLiteral("/Window"), window, QStringLiteral("Show"));
    message << page;
    QDBusConnection::sessionBus().asyncCall(message);
}
