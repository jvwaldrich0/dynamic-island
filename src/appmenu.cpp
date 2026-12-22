#include "appmenu.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>

namespace
{
const QString kMenu = QStringLiteral("com.canonical.dbusmenu");
// Plasma starts collecting menus while someone has this name; its own applet takes it too.
const QString kView = QStringLiteral("org.kde.kappmenuview");
constexpr int kTimeout = 3000;

QDBusMessage call(const QString &service, const QString &path, const QString &method)
{
    return QDBusMessage::createMethodCall(service, path, kMenu, method);
}

// The label without the mark of its underlined letter; "__" is a real underscore.
QString plain(const QString &text)
{
    QString out;
    for (qsizetype i = 0; i < text.size(); ++i) {
        if (text[i] == QLatin1Char('_') && i + 1 < text.size())
            ++i;
        out += text[i];
    }
    return out;
}
}

AppMenu::AppMenu(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<TrayMenuItem>();
    // An app that changes one entry often changes several.
    m_refresh.setSingleShot(true);
    m_refresh.setInterval(80);
    connect(&m_refresh, &QTimer::timeout, this, [this] {
        layout(0);
        Q_EMIT stale();
    });
}

AppMenu::~AppMenu()
{
    setEnabled(false);
}

void AppMenu::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    m_enabled = enabled;
    if (auto *bus = QDBusConnection::sessionBus().interface()) {
        if (enabled)
            bus->registerService(kView, QDBusConnectionInterface::QueueService, QDBusConnectionInterface::DontAllowReplacement);
        else
            bus->unregisterService(kView);
    }
    if (!enabled)
        follow({}, {});
    Q_EMIT enabledChanged();
}

void AppMenu::listen(bool on)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    for (const char *name : {"LayoutUpdated", "ItemsPropertiesUpdated"}) {
        if (on)
            bus.connect(m_service, m_path, kMenu, QLatin1String(name), this, SLOT(changed()));
        else
            bus.disconnect(m_service, m_path, kMenu, QLatin1String(name), this, SLOT(changed()));
    }
}

void AppMenu::follow(const QString &service, const QString &path)
{
    if (service == m_service && path == m_path)
        return;
    if (!m_service.isEmpty())
        listen(false);
    ++m_turn;
    m_refresh.stop();
    // A path that isn't one would make every call fail.
    const bool there = !service.isEmpty() && path.startsWith(QLatin1Char('/'));
    m_service = there ? service : QString();
    m_path = there ? path : QString();
    if (!m_menus.isEmpty()) {
        m_menus.clear();
        Q_EMIT menusChanged();
    }
    if (!there)
        return;
    listen(true);
    layout(0);
}

void AppMenu::changed()
{
    m_refresh.start();
}

void AppMenu::layout(int id)
{
    if (m_service.isEmpty())
        return;
    // One level: deeper ones are asked for as they open.
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call(m_service, m_path, QStringLiteral("GetLayout")) << id << 1 << QStringList(), kTimeout), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch, id, turn = m_turn] {
        watch->deleteLater();
        if (turn != m_turn)
            return;
        const QDBusPendingReply<uint, TrayMenuItem> reply = *watch;
        const QVariantList found = reply.isValid() ? entries(reply.argumentAt<1>()) : QVariantList();
        if (id != 0) {
            Q_EMIT loaded(id, found);
        } else if (found != m_menus) {
            m_menus = found;
            Q_EMIT menusChanged();
        }
    });
}

void AppMenu::load(int id, bool opening)
{
    if (!opening || m_service.isEmpty()) {
        layout(id);
        return;
    }
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call(m_service, m_path, QStringLiteral("AboutToShow")) << id, kTimeout), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch, id, turn = m_turn] {
        watch->deleteLater();
        if (turn != m_turn)
            return;
        tell(id, QStringLiteral("opened"));
        layout(id);
    });
}

void AppMenu::pick(int id)
{
    tell(id, QStringLiteral("clicked"));
}

void AppMenu::shut(int id)
{
    tell(id, QStringLiteral("closed"));
}

void AppMenu::tell(int id, const QString &type)
{
    if (m_service.isEmpty())
        return;
    QDBusConnection::sessionBus().asyncCall(call(m_service, m_path, QStringLiteral("Event"))
                                            << id << type << QVariant::fromValue(QDBusVariant(0)) << uint(QDateTime::currentSecsSinceEpoch()));
}

QString AppMenu::shortcut(const QVariant &value)
{
    QList<QStringList> keys;
    if (value.canConvert<QDBusArgument>())
        keys = qdbus_cast<QList<QStringList>>(value.value<QDBusArgument>());
    else
        keys = value.value<QList<QStringList>>();
    if (keys.isEmpty())
        return {};
    // More than one are the steps of a shortcut like Ctrl+K, Ctrl+O.
    QStringList steps;
    for (const QStringList &step : std::as_const(keys)) {
        QStringList names;
        for (const QString &key : step) {
            names << (key == QLatin1String("Control") ? QStringLiteral("Ctrl")
                      : key == QLatin1String("Super") ? QStringLiteral("Meta")
                      : key == QLatin1String("plus")  ? QStringLiteral("+")
                      : key == QLatin1String("minus") ? QStringLiteral("-")
                      : key.size() == 1               ? key.toUpper()
                                                      : key);
        }
        steps << names.join(QLatin1Char('+'));
    }
    return steps.join(QStringLiteral(", "));
}

QVariantList AppMenu::entries(const TrayMenuItem &menu)
{
    QVariantList out;
    bool line = false;
    for (const TrayMenuItem &child : menu.children) {
        const QVariantMap &p = child.props;
        if (!p.value(QStringLiteral("visible"), true).toBool())
            continue;
        // A line only between two entries, whatever was hidden around it.
        if (p.value(QStringLiteral("type")).toString() == QLatin1String("separator")) {
            line = !out.isEmpty();
            continue;
        }
        const QString text = plain(p.value(QStringLiteral("label")).toString());
        if (text.isEmpty())
            continue;
        if (line)
            out << QVariantMap{{QStringLiteral("id"), -1}, {QStringLiteral("separator"), true}};
        line = false;
        out << QVariantMap{
            {QStringLiteral("id"), child.id},
            {QStringLiteral("text"), text},
            {QStringLiteral("enabled"), p.value(QStringLiteral("enabled"), true).toBool()},
            {QStringLiteral("separator"), false},
            {QStringLiteral("submenu"), !child.children.isEmpty() || p.value(QStringLiteral("children-display")).toString() == QLatin1String("submenu")},
            {QStringLiteral("toggle"), p.value(QStringLiteral("toggle-type")).toString()},
            {QStringLiteral("on"), p.value(QStringLiteral("toggle-state")).toInt() == 1},
            {QStringLiteral("icon"), p.value(QStringLiteral("icon-name")).toString()},
            {QStringLiteral("shortcut"), shortcut(p.value(QStringLiteral("shortcut")))},
        };
    }
    return out;
}
