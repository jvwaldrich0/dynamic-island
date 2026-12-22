#include "virtualdesktops.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>

#include <algorithm>

namespace
{
const QString kService = QStringLiteral("org.kde.KWin");
const QString kPath = QStringLiteral("/VirtualDesktopManager");
const QString kInterface = QStringLiteral("org.kde.KWin.VirtualDesktopManager");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");

// KWin's a(iss) or a(uss): place, id and name.
QVariantList readDesktops(const QVariant &value)
{
    QVariantList out;
    if (!value.canConvert<QDBusArgument>())
        return out;
    const auto arg = value.value<QDBusArgument>();
    if (arg.currentType() != QDBusArgument::ArrayType)
        return out;
    QList<std::pair<int, QVariantMap>> found;
    arg.beginArray();
    while (!arg.atEnd()) {
        QString id, name;
        arg.beginStructure();
        const int place = arg.asVariant().toInt();
        arg >> id >> name;
        arg.endStructure();
        found.append({place, {{QStringLiteral("id"), id}, {QStringLiteral("name"), name}}});
    }
    arg.endArray();
    std::stable_sort(found.begin(), found.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    for (const auto &desktop : std::as_const(found))
        out.append(desktop.second);
    return out;
}
}

VirtualDesktops::VirtualDesktops(QObject *parent)
    : QObject(parent)
    , m_watcher(kService, QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForOwnerChange)
{
    // KWin can be restarted under the island.
    connect(&m_watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, &VirtualDesktops::reload);
}

void VirtualDesktops::listen(bool on)
{
    auto bus = QDBusConnection::sessionBus();
    for (const char *signal : {"desktopCreated", "desktopRemoved", "desktopDataChanged"}) {
        const QString name = QString::fromLatin1(signal);
        if (on)
            bus.connect(kService, kPath, kInterface, name, this, SLOT(reload()));
        else
            bus.disconnect(kService, kPath, kInterface, name, this, SLOT(reload()));
    }
    const QString name = QStringLiteral("currentChanged");
    if (on)
        bus.connect(kService, kPath, kInterface, name, this, SLOT(onCurrent(QString)));
    else
        bus.disconnect(kService, kPath, kInterface, name, this, SLOT(onCurrent(QString)));
}

void VirtualDesktops::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    listen(on);
    if (on) {
        reload();
    } else {
        ++m_request;
        setDesktops({});
        onCurrent({});
    }
    Q_EMIT enabledChanged();
}

void VirtualDesktops::reload()
{
    if (!m_enabled)
        return;
    const int request = ++m_request;
    auto msg = QDBusMessage::createMethodCall(kService, kPath, kProperties, QStringLiteral("GetAll"));
    msg << kInterface;
    msg.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, request] {
        watcher->deleteLater();
        if (request != m_request)
            return;
        const QDBusPendingReply<QVariantMap> reply = *watcher;
        const QVariantMap all = reply.isError() ? QVariantMap() : reply.value();
        setDesktops(readDesktops(all.value(QStringLiteral("desktops"))));
        onCurrent(all.value(QStringLiteral("current")).toString());
    });
}

void VirtualDesktops::setDesktops(const QVariantList &desktops)
{
    if (desktops == m_desktops)
        return;
    m_desktops = desktops;
    Q_EMIT desktopsChanged();
}

void VirtualDesktops::onCurrent(const QString &id)
{
    if (id == m_current)
        return;
    m_current = id;
    Q_EMIT currentChanged();
}

void VirtualDesktops::activate(const QString &id)
{
    if (id.isEmpty() || id == m_current)
        return;
    auto msg = QDBusMessage::createMethodCall(kService, kPath, kProperties, QStringLiteral("Set"));
    msg << kInterface << QStringLiteral("current") << QVariant::fromValue(QDBusVariant(id));
    QDBusConnection::sessionBus().asyncCall(msg);
}

void VirtualDesktops::step(int by)
{
    if (m_desktops.isEmpty())
        return;
    const auto at = std::find_if(m_desktops.cbegin(), m_desktops.cend(), [this](const QVariant &d) {
        return d.toMap().value(QStringLiteral("id")).toString() == m_current;
    });
    if (at == m_desktops.cend())
        return;
    const int to = std::clamp(int(at - m_desktops.cbegin()) + by, 0, int(m_desktops.size()) - 1);
    activate(m_desktops.at(to).toMap().value(QStringLiteral("id")).toString());
}
