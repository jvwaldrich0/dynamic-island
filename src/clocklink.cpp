#include "clocklink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <ctime>

ClockLink::ClockLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Clock"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &ClockLink::fetch);
    // Ended by accident it is back in a second, and what it said still holds. Uninstalled, the island's own timer is back.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (!appInstalled())
            unlink();
    });
    if (appInstalled())
        fetch();
}

bool ClockLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

void ClockLink::unlink()
{
    if (!m_linked)
        return;
    m_linked = false;
    m_timers.clear();
    m_rings.clear();
    Q_EMIT changed();
}

void ClockLink::fetch()
{
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Clock"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        const QJsonObject state = reply.isError() ? QJsonObject() : QJsonDocument::fromJson(reply.value().toUtf8()).object();
        if (state.isEmpty()) {
            if (!appInstalled())
                unlink();
            return;
        }
        // Its timers end by the clock that counts from the start of the computer.
        timespec boot;
        clock_gettime(CLOCK_BOOTTIME, &boot);
        const double toWall = double(QDateTime::currentMSecsSinceEpoch() - boot.tv_sec * 1000 - boot.tv_nsec / 1000000);
        m_timers.clear();
        for (const auto &v : state.value(QStringLiteral("timers")).toArray()) {
            QVariantMap timer = v.toObject().toVariantMap();
            timer.insert(QStringLiteral("endMs"), timer.value(QStringLiteral("end")).toDouble() + toWall);
            m_timers << timer;
        }
        m_rings.clear();
        for (const auto &v : state.value(QStringLiteral("rings")).toArray())
            if (!v.toObject().value(QStringLiteral("snoozed")).toBool())
                m_rings << v.toObject().toVariantMap();
        m_snooze = state.value(QStringLiteral("settings")).toObject().value(QStringLiteral("snooze")).toInt(10);
        m_linked = true;
        Q_EMIT changed();
    });
}

void ClockLink::call(const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Clock"), m_app, method);
    message.setArguments(arguments);
    QDBusConnection::sessionBus().asyncCall(message);
}

static QString json(const QJsonObject &object)
{
    return QString::fromUtf8(QJsonDocument(object).toJson(QJsonDocument::Compact));
}

void ClockLink::start(qint64 ms)
{
    call(QStringLiteral("SetTimer"), {json({{QStringLiteral("length"), ms}, {QStringLiteral("sound"), QStringLiteral("marimba")}, {QStringLiteral("start"), true}, {QStringLiteral("once"), true}})});
}

void ClockLink::startPomodoro(int work, int rest, int longRest, int every)
{
    call(QStringLiteral("StartPomodoro"), {json({{QStringLiteral("work"), work}, {QStringLiteral("break"), rest}, {QStringLiteral("longBreak"), longRest}, {QStringLiteral("every"), every}})});
}

void ClockLink::act(const QString &method, const QString &id)
{
    call(method, {id});
}

void ClockLink::addTime(const QString &id, qint64 ms)
{
    call(QStringLiteral("AddTime"), {id, ms});
}
