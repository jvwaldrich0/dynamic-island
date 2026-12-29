#include "vaultlink.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QProcess>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
const QString kApp = u"io.github.jvwaldrich0.VitroKeepass"_s;
const QString kPath = u"/Vault"_s;

QString findProgram()
{
    // Its installer puts it in ~/.local/bin, which the session's PATH may not have.
    const QString found = QStandardPaths::findExecutable(u"vitro-keepass"_s);
    return found.isEmpty() ? QStandardPaths::findExecutable(u"vitro-keepass"_s, {QDir::homePath() + u"/.local/bin"_s}) : found;
}
}

VaultLink::VaultLink(QObject *parent)
    : VaultLink(findProgram(), parent)
{
}

VaultLink::VaultLink(const QString &program, QObject *parent)
    : QObject(parent)
    , m_program(program)
{
    m_tick.setInterval(250);
    connect(&m_tick, &QTimer::timeout, this, [this] {
        if (left() == 0)
            m_tick.stop();
        Q_EMIT leftChanged();
    });
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    bus.connect(kApp, kPath, kApp, u"Changed"_s, this, SLOT(fetch()));
    bus.connect(kApp, kPath, kApp, u"Cleared"_s, this, SLOT(onCleared()));
    auto *watcher = new QDBusServiceWatcher(kApp, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &VaultLink::fetch);
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, &VaultLink::gone);
    if (bus.interface()->isServiceRegistered(kApp))
        fetch();
}

int VaultLink::left() const
{
    return m_seconds > 0 ? qMax(0, int((m_seconds * 1000 - m_since.elapsed() + 999) / 1000)) : 0;
}

QDBusPendingCallWatcher *VaultLink::call(const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(kApp, kPath, kApp, method);
    message.setArguments(arguments);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, watcher, &QObject::deleteLater);
    return watcher;
}

void VaultLink::fetch()
{
    auto *watcher = call(u"State"_s);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        const QDBusPendingReply<QVariantMap> reply = *watcher;
        if (reply.isError())
            return;
        const QVariantMap state = reply.value();
        m_running = true;
        m_open = state.value(u"open"_s).toBool();
        m_allowed = state.value(u"allowed"_s).toBool();
        m_name = state.value(u"name"_s).toString();
        m_seconds = state.value(u"left"_s).toInt();
        m_since.start();
        if (m_seconds > 0)
            m_tick.start();
        Q_EMIT changed();
        Q_EMIT leftChanged();
        search();
    });
}

void VaultLink::gone()
{
    m_running = m_open = m_allowed = false;
    m_name.clear();
    m_seconds = 0;
    search();
    Q_EMIT changed();
    Q_EMIT leftChanged();
}

void VaultLink::onCleared()
{
    m_seconds = 0;
    Q_EMIT leftChanged();
    Q_EMIT cleared();
}

void VaultLink::setQuery(const QString &query)
{
    if (query == m_query)
        return;
    m_query = query;
    Q_EMIT queryChanged();
    search();
}

void VaultLink::search()
{
    const int asked = ++m_asked;
    if (!m_open || !m_allowed) {
        setEntries({});
        setLooking(false);
        return;
    }
    setLooking(true);
    auto *watcher = call(u"Search"_s, {m_query});
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, asked] {
        const QDBusPendingReply<QString> reply = *watcher;
        if (asked != m_asked)
            return;
        setEntries(reply.isError() ? QVariantList() : QJsonDocument::fromJson(reply.value().toUtf8()).array().toVariantList());
        setLooking(false);
    });
}

void VaultLink::setLooking(bool looking)
{
    if (looking == m_looking)
        return;
    m_looking = looking;
    Q_EMIT lookingChanged();
}

void VaultLink::setEntries(const QVariantList &entries)
{
    if (entries == m_entries)
        return;
    m_entries = entries;
    Q_EMIT entriesChanged();
}

void VaultLink::copy(const QString &id, const QString &what)
{
    auto *watcher = call(u"Copy"_s, {id, what});
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, what] {
        const QDBusPendingReply<bool> reply = *watcher;
        Q_EMIT copied(what, !reply.isError() && reply.value());
    });
}

void VaultLink::lock()
{
    if (m_running)
        call(u"Lock"_s);
}

void VaultLink::show(const QString &page)
{
    if (m_running)
        call(u"Show"_s, {page});
    else if (!m_program.isEmpty())
        QProcess::startDetached(m_program, {});
}
