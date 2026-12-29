#include "contactslink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace
{
const QString kPath = QStringLiteral("/Contacts");

QDBusMessage ask(const QString &app, const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(app, kPath, app, method);
    message.setArguments(arguments);
    message.setAutoStartService(false); // it runs by itself where it's used
    return message;
}
}

ContactsLink::ContactsLink(QObject *parent, const QString &app)
    : QObject(parent)
    , m_app(app)
{
    m_soon.setSingleShot(true);
    m_soon.setInterval(100);
    connect(&m_soon, &QTimer::timeout, this, &ContactsLink::fetch);
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(m_app, kPath, m_app, QStringLiteral("Changed"), &m_soon, SLOT(start()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &ContactsLink::fetch);
    // Ended by accident it is back in a second. Uninstalled, its birthdays go too.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (m_birthdays.isEmpty() || QDBusConnection::sessionBus().interface()->activatableServiceNames().value().contains(m_app))
            return;
        ++m_round;
        m_birthdays.clear();
        Q_EMIT changed();
    });
    fetch();
}

void ContactsLink::fetch()
{
    m_soon.stop();
    const int round = ++m_round;
    const QDate today = QDate::currentDate(); // the app also says that it changed when a day begins
    auto *watcher = new QDBusPendingCallWatcher(
        QDBusConnection::sessionBus().asyncCall(ask(m_app, QStringLiteral("Birthdays"), {today.addDays(-366).toString(Qt::ISODate), today.addDays(400).toString(Qt::ISODate)})), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, round] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        // Without an answer what it said before holds.
        if (round != m_round || reply.isError())
            return;
        m_birthdays.clear();
        const auto all = QJsonDocument::fromJson(reply.value().toUtf8()).array();
        for (const auto &v : all) {
            const QJsonObject o = v.toObject();
            const QDate day = QDate::fromString(o.value(QStringLiteral("date")).toString(), Qt::ISODate);
            const QString name = o.value(QStringLiteral("name")).toString();
            // Not there when the year isn't known.
            const int age = o.value(QStringLiteral("age")).toInt();
            if (day.isValid() && !name.isEmpty())
                m_birthdays << Birthday{day, name, age > 0 ? name + QStringLiteral(" turns ") + QString::number(age) : QStringLiteral("Birthday of ") + name};
        }
        Q_EMIT changed();
    });
}

QList<ContactsLink::Birthday> ContactsLink::birthdays(QDate from, QDate to) const
{
    QList<Birthday> out;
    for (const auto &one : std::as_const(m_birthdays))
        if (one.day >= from && one.day <= to)
            out << one;
    return out;
}

void ContactsLink::find(const QString &query, int most)
{
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(ask(m_app, QStringLiteral("Search"), {query, most})), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, query] {
        watcher->deleteLater();
        const QDBusPendingReply<QString> reply = *watcher;
        if (!reply.isError())
            Q_EMIT found(query, results(reply.value().toUtf8()));
    });
}

QVariantList ContactsLink::results(const QByteArray &answer)
{
    QVariantList list;
    const auto all = QJsonDocument::fromJson(answer).array();
    for (const auto &v : all) {
        const QJsonObject o = v.toObject();
        const auto first = [&o](const char *kind) { return o.value(QLatin1String(kind)).toArray().at(0).toObject().value(QStringLiteral("value")).toString(); };
        const QString phone = first("phones"), mail = first("emails");
        QVariantList actions;
        const auto copy = [&actions](const QString &text, const QString &value, const char *icon) {
            if (!value.isEmpty())
                actions << QVariantMap{{QStringLiteral("text"), text}, {QStringLiteral("icon"), QLatin1String(icon)}, {QStringLiteral("copy"), value}};
        };
        copy(QStringLiteral("Copy the number"), phone, "call-start-symbolic");
        copy(QStringLiteral("Copy the e-mail"), mail, "mail-message-symbolic");
        QStringList under{o.value(QStringLiteral("company")).toString(), phone, mail};
        under.removeAll(QString());
        list << QVariantMap{
            {QStringLiteral("key"), QString(QStringLiteral("vitro-contacts:") + QString::number(o.value(QStringLiteral("id")).toInteger()))},
            {QStringLiteral("runner"), QStringLiteral("vitro-contacts")},
            {QStringLiteral("title"), o.value(QStringLiteral("name")).toString()},
            {QStringLiteral("subtitle"), under.join(QStringLiteral(" · "))},
            {QStringLiteral("category"), QStringLiteral("Vitro Contacts")},
            {QStringLiteral("icon"), QStringLiteral("io.github.jvwaldrich0.VitroContacts")},
            {QStringLiteral("actions"), actions},
        };
    }
    return list;
}

void ContactsLink::show(qint64 person) const
{
    QDBusConnection::sessionBus().send(ask(m_app, QStringLiteral("Show"), {qlonglong(person)}));
}
