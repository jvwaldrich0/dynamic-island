#include "calendarlink.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>

CalendarLink::CalendarLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
    , m_from(QDate::currentDate().addMonths(-1))
    , m_to(QDate::currentDate().addMonths(2))
{
    m_soon.setSingleShot(true);
    m_soon.setInterval(100);
    connect(&m_soon, &QTimer::timeout, this, &CalendarLink::fetch);
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Calendar"), m_app, QStringLiteral("Changed"), &m_soon, SLOT(start()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &CalendarLink::fetch);
    // Ended by accident it is back in a second, and what it said still holds. Uninstalled, the island is on its own again.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (!appInstalled())
            unlink();
    });
    if (appInstalled())
        fetch();
}

bool CalendarLink::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

void CalendarLink::unlink()
{
    ++m_round;
    if (!m_linked)
        return;
    m_linked = false;
    m_events.clear();
    m_google.clear();
    m_marks.clear();
    m_staleGoogle.clear();
    m_staleMarks.clear();
    Q_EMIT changed();
}

QString CalendarLink::googleId(const QString &url)
{
    static const QRegularExpression id(QStringLiteral("^(?:https|webcal)://(?:calendar|www)\\.google\\.com/calendar/ical/([^/]+)/"));
    return QUrl::fromPercentEncoding(id.match(url).captured(1).toLatin1());
}

static QString markOf(const QString &url)
{
    QString text = url.trimmed();
    if (text.startsWith(QLatin1String("webcal://")))
        text.replace(0, 6, QStringLiteral("https"));
    return QString::fromLatin1(QCryptographicHash::hash(QUrl(text).toString(QUrl::FullyEncoded).toUtf8(), QCryptographicHash::Sha256).toHex());
}

bool CalendarLink::coversUrl(const QString &url) const
{
    return m_marks.contains(markOf(url)) || m_google.contains(googleId(url));
}

QSet<QString> CalendarLink::staleFor(const QStringList &urls, const QString &google) const
{
    QSet<QString> out;
    const auto take = [&out](const QHash<QString, QString> &from, const QString &key) {
        if (from.contains(key))
            out << from.value(key);
    };
    take(m_staleGoogle, google);
    for (const auto &url : urls) {
        take(m_staleMarks, markOf(url));
        take(m_staleGoogle, googleId(url));
    }
    return out;
}

void CalendarLink::fetch()
{
    m_soon.stop();
    const int round = ++m_round;
    const auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Calendar"), m_app, QStringLiteral("State"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, round] {
        watcher->deleteLater();
        if (round != m_round)
            return;
        const QDBusPendingReply<QString> reply = *watcher;
        const QJsonObject state = reply.isError() ? QJsonObject() : QJsonDocument::fromJson(reply.value().toUtf8()).object();
        if (!state.isEmpty())
            fetchEvents(state);
        else if (!appInstalled())
            unlink();
    });
}

void CalendarLink::fetchEvents(const QJsonObject &state)
{
    const int round = m_round;
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Calendar"), m_app, QStringLiteral("Events"));
    message.setArguments({m_from.toString(Qt::ISODate), m_to.toString(Qt::ISODate)});
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, round, state] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        // Without an answer what it said before holds.
        if (round != m_round || reply.isError())
            return;
        m_events.clear();
        for (const auto &v : QJsonDocument::fromJson(reply.value().toUtf8()).object().value(QStringLiteral("events")).toArray()) {
            const QJsonObject o = v.toObject();
            if (o.value(QStringLiteral("cancelled")).toBool())
                continue;
            Occurrence one{o.value(QStringLiteral("calendar")).toString(), o.value(QStringLiteral("title")).toString(), o.value(QStringLiteral("link")).toString(), {}, {},
                           o.value(QStringLiteral("allDay")).toBool(), o.value(QStringLiteral("reminds")).toBool()};
            if (one.allDay) {
                one.start = QDate::fromString(o.value(QStringLiteral("start")).toString(), Qt::ISODate).startOfDay();
                one.end = QDate::fromString(o.value(QStringLiteral("end")).toString(), Qt::ISODate).startOfDay();
            } else {
                one.start = QDateTime::fromMSecsSinceEpoch(qint64(o.value(QStringLiteral("at")).toDouble()));
                one.end = QDateTime::fromMSecsSinceEpoch(qint64(o.value(QStringLiteral("until")).toDouble()));
            }
            if (one.start.isValid() && one.end.isValid())
                m_events << one;
        }
        QHash<QString, bool> fresh;
        QHash<QString, QString> marks;
        for (const auto &v : state.value(QStringLiteral("accounts")).toArray()) {
            const QJsonObject o = v.toObject();
            const QString how = o.value(QStringLiteral("state")).toString();
            // Without a network the island couldn't do better.
            fresh.insert(o.value(QStringLiteral("id")).toString(), o.value(QStringLiteral("last")).toDouble() > 0 && how != QLatin1String("password") && how != QLatin1String("error"));
            marks.insert(o.value(QStringLiteral("id")).toString(), o.value(QStringLiteral("mark")).toString());
        }
        m_google.clear();
        m_marks.clear();
        m_staleGoogle.clear();
        m_staleMarks.clear();
        for (const auto &v : state.value(QStringLiteral("calendars")).toArray()) {
            const QJsonObject o = v.toObject();
            const QString account = o.value(QStringLiteral("account")).toString(), id = o.value(QStringLiteral("id")).toString();
            const bool good = fresh.value(account) && !o.value(QStringLiteral("gone")).toBool();
            if (const QString google = o.value(QStringLiteral("google")).toString(); !google.isEmpty())
                good ? void(m_google << google) : void(m_staleGoogle.insert(google, id));
            if (const QString mark = marks.value(account); !mark.isEmpty())
                good ? void(m_marks << mark) : void(m_staleMarks.insert(mark, id));
        }
        m_linked = true;
        Q_EMIT changed();
    });
}

QList<CalendarLink::Occurrence> CalendarLink::occurrences(QDate from, QDate to)
{
    if (m_linked && (from < m_from || to > m_to)) {
        m_from = qMin(m_from, from.addDays(-31));
        m_to = qMax(m_to, to.addDays(31));
        m_soon.start();
    }
    QList<Occurrence> out;
    for (const auto &o : std::as_const(m_events)) {
        const QDateTime end = o.allDay ? o.end.date().addDays(1).startOfDay() : o.end;
        if (o.start < to.addDays(1).startOfDay() && (end > from.startOfDay() || (end == o.start && o.start >= from.startOfDay())))
            out << o;
    }
    return out;
}
