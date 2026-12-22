#include "trayhost.h"
#include "traymenu.h"

#include <KWaylandExtras>
#include <KWindowSystem>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QDirIterator>
#include <QFutureWatcher>
#include <QImage>
#include <QPixmap>
#include <QtEndian>

#include <algorithm>

namespace
{
const QString kWatcher = QStringLiteral("org.kde.StatusNotifierWatcher");
const QString kWatcherPath = QStringLiteral("/StatusNotifierWatcher");
const QString kItem = QStringLiteral("org.kde.StatusNotifierItem");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");

QString text(const QVariantMap &props, const char *key)
{
    return props.value(QLatin1String(key)).toString();
}
}

QDBusArgument &operator<<(QDBusArgument &arg, const TrayPixmap &p)
{
    arg.beginStructure();
    arg << p.width << p.height << p.data;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, TrayPixmap &p)
{
    arg.beginStructure();
    arg >> p.width >> p.height >> p.data;
    arg.endStructure();
    return arg;
}

TrayItem::TrayItem(const QString &address, QObject *parent)
    : QObject(parent)
    , m_address(address)
{
    std::tie(m_service, m_path) = splitAddress(address);
    m_refresh.setSingleShot(true);
    // Apps announce a new icon, title and status one after the other.
    m_refresh.setInterval(50);
    connect(&m_refresh, &QTimer::timeout, this, &TrayItem::refresh);
    for (const char *name : {"NewTitle", "NewIcon", "NewAttentionIcon", "NewStatus", "NewIconThemePath", "NewMenu"})
        QDBusConnection::sessionBus().connect(m_service, m_path, kItem, QLatin1String(name), this, SLOT(refreshSoon()));
    refresh();
}

QPair<QString, QString> TrayItem::splitAddress(const QString &address)
{
    const qsizetype slash = address.indexOf(QLatin1Char('/'));
    return slash < 0 ? qMakePair(address, QStringLiteral("/StatusNotifierItem")) : qMakePair(address.left(slash), address.mid(slash));
}

QIcon TrayItem::iconFrom(const TrayPixmaps &pixmaps)
{
    QIcon icon;
    for (const TrayPixmap &p : pixmaps) {
        // The sizes come from another program, so they are checked against the data that came with them.
        if (p.width <= 0 || p.height <= 0 || p.width > 1024 || p.height > 1024 || p.data.size() != qsizetype(p.width) * p.height * 4)
            continue;
        QImage image(p.width, p.height, QImage::Format_ARGB32);
        for (int y = 0; y < p.height; ++y)
            qFromBigEndian<quint32>(p.data.constData() + qsizetype(y) * p.width * 4, p.width, image.scanLine(y));
        icon.addPixmap(QPixmap::fromImage(image));
    }
    return icon;
}

QString TrayItem::iconFile(const QString &themePath, const QString &name)
{
    if (themePath.isEmpty() || name.isEmpty() || name.contains(QLatin1Char('/')) || !QDir(themePath).exists())
        return {};
    QString best;
    qint64 size = -1;
    QDirIterator files(themePath, {name + QStringLiteral(".svg"), name + QStringLiteral(".png")}, QDir::Files, QDirIterator::Subdirectories);
    while (files.hasNext()) {
        const QFileInfo f = files.nextFileInfo();
        if (f.suffix() == QLatin1String("svg"))
            return f.filePath();
        // The largest picture scales down best.
        if (f.size() > size) {
            size = f.size();
            best = f.filePath();
        }
    }
    return best;
}

bool TrayItem::isGlyph(const QImage &picture)
{
    const QImage image = picture.convertToFormat(QImage::Format_ARGB32);
    int darkest = 255, lightest = 0;
    for (int y = 0; y < image.height(); ++y) {
        const auto *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
        for (int x = 0; x < image.width(); ++x) {
            const QRgb c = line[x];
            // The faint edges are too rounded to tell their colour.
            if (qAlpha(c) < 64)
                continue;
            const auto [low, high] = std::minmax({qRed(c), qGreen(c), qBlue(c)});
            if (high - low > 24)
                return false;
            darkest = std::min(darkest, low);
            lightest = std::max(lightest, high);
        }
    }
    return lightest >= darkest && lightest - darkest <= 48;
}

QVariantMap TrayItem::describe(const QString &address, const QVariantMap &props)
{
    const QString status = text(props, "Status");
    const bool attention = status == QLatin1String("NeedsAttention")
        && (!text(props, "AttentionIconName").isEmpty() || !qdbus_cast<TrayPixmaps>(props.value(QStringLiteral("AttentionIconPixmap"))).isEmpty());
    const QString name = text(props, attention ? "AttentionIconName" : "IconName");
    QString iconName;
    QIcon icon;
    const auto pixmaps = qdbus_cast<TrayPixmaps>(props.value(attention ? QStringLiteral("AttentionIconPixmap") : QStringLiteral("IconPixmap")));
    const QString own = iconFile(text(props, "IconThemePath"), name);
    if (!own.isEmpty())
        icon = QIcon(own);
    else if (name.startsWith(QLatin1Char('/')))
        icon = QIcon(name);
    // hasThemeIcon() wants the exact name. Without a picture to use instead, the name still goes on:
    // the theme may have a close one (video for video-card-inactive), and the island a stand-in.
    else if (!name.isEmpty() && (pixmaps.isEmpty() || QIcon::hasThemeIcon(name)))
        iconName = name;
    else
        icon = iconFrom(pixmaps);
    const QImage picture = (iconName.isEmpty() ? icon : QIcon::fromTheme(iconName)).pixmap(22, 22).toImage();
    const QString id = text(props, "Id");
    const QString title = text(props, "Title");
    return {{QStringLiteral("key"), address},
            {QStringLiteral("id"), id},
            {QStringLiteral("title"), title.isEmpty() ? id : title},
            {QStringLiteral("status"), status.isEmpty() ? QStringLiteral("Active") : status},
            {QStringLiteral("iconName"), iconName},
            {QStringLiteral("icon"), iconName.isEmpty() && !icon.isNull() ? QVariant::fromValue(icon) : QVariant()},
            {QStringLiteral("glyph"), isGlyph(picture)},
            {QStringLiteral("menuOnly"), props.value(QStringLiteral("ItemIsMenu")).toBool()}};
}

QString TrayItem::menuPath() const
{
    const QString path = m_props.value(QStringLiteral("Menu")).value<QDBusObjectPath>().path();
    // What Plasma's own library says when there is no menu.
    return path == QLatin1String("/NO_DBUSMENU") || path == QLatin1String("/") ? QString() : path;
}

void TrayItem::refresh()
{
    QDBusMessage get = QDBusMessage::createMethodCall(m_service, m_path, kProperties, QStringLiteral("GetAll"));
    get << kItem;
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(get), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch] {
        watch->deleteLater();
        const QDBusPendingReply<QVariantMap> reply = *watch;
        if (!reply.isValid())
            return;
        m_props = reply.value();
        m_description = describe(m_address, m_props);
        Q_EMIT changed();
    });
}

void TrayItem::call(const QString &method, const QVariantList &args, std::function<void()> failed)
{
    QDBusMessage message = QDBusMessage::createMethodCall(m_service, m_path, kItem, method);
    message.setArguments(args);
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [watch, failed] {
        watch->deleteLater();
        if (watch->isError() && failed)
            failed();
    });
}

TrayHost::TrayHost(QObject *parent)
    : QObject(parent)
    , m_hostName(QStringLiteral("org.kde.StatusNotifierHost-%1").arg(QCoreApplication::applicationPid()))
{
    qDBusRegisterMetaType<TrayPixmap>();
    qDBusRegisterMetaType<TrayPixmaps>();
    m_rebuild.setSingleShot(true);
    m_rebuild.setInterval(0);
    connect(&m_rebuild, &QTimer::timeout, this, &TrayHost::rebuild);
    // The watcher lives in kded, which can restart.
    auto *service = new QDBusServiceWatcher(kWatcher, QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(service, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &owner) {
        if (!m_enabled)
            return;
        clear();
        if (!owner.isEmpty())
            connectWatcher();
    });
}

void TrayHost::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (on) {
        bus.registerService(m_hostName);
        connectWatcher();
    } else {
        bus.disconnect(kWatcher, kWatcherPath, kWatcher, QStringLiteral("StatusNotifierItemRegistered"), this, SLOT(add(QString)));
        bus.disconnect(kWatcher, kWatcherPath, kWatcher, QStringLiteral("StatusNotifierItemUnregistered"), this, SLOT(remove(QString)));
        bus.unregisterService(m_hostName);
        clear();
    }
    Q_EMIT enabledChanged();
}

void TrayHost::connectWatcher()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    // connect() ignores a repeat of the same connection.
    bus.connect(kWatcher, kWatcherPath, kWatcher, QStringLiteral("StatusNotifierItemRegistered"), this, SLOT(add(QString)));
    bus.connect(kWatcher, kWatcherPath, kWatcher, QStringLiteral("StatusNotifierItemUnregistered"), this, SLOT(remove(QString)));
    // Apps only publish an icon while there is a host to show it.
    bus.asyncCall(QDBusMessage::createMethodCall(kWatcher, kWatcherPath, kWatcher, QStringLiteral("RegisterStatusNotifierHost")) << m_hostName);
    QDBusMessage get = QDBusMessage::createMethodCall(kWatcher, kWatcherPath, kProperties, QStringLiteral("Get"));
    get << kWatcher << QStringLiteral("RegisteredStatusNotifierItems");
    auto *watch = new QDBusPendingCallWatcher(bus.asyncCall(get), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch] {
        watch->deleteLater();
        const QDBusPendingReply<QDBusVariant> reply = *watch;
        if (m_enabled && reply.isValid())
            for (const QString &address : reply.value().variant().toStringList())
                add(address);
    });
}

void TrayHost::add(const QString &address)
{
    if (!m_enabled || m_byAddress.contains(address))
        return;
    auto *item = new TrayItem(address, this);
    m_byAddress.insert(address, item);
    connect(item, &TrayItem::changed, &m_rebuild, qOverload<>(&QTimer::start));
}

void TrayHost::remove(const QString &address)
{
    if (TrayItem *item = m_byAddress.take(address)) {
        item->deleteLater();
        m_rebuild.start();
    }
}

void TrayHost::clear()
{
    qDeleteAll(m_byAddress);
    m_byAddress.clear();
    rebuild();
}

void TrayHost::rebuild()
{
    QVariantList list;
    for (const TrayItem *item : std::as_const(m_byAddress))
        if (item->ready())
            list << item->description();
    // By title, so an icon keeps its place when others come and go.
    std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        const int c = QString::compare(x.value(QStringLiteral("title")).toString(), y.value(QStringLiteral("title")).toString(), Qt::CaseInsensitive);
        return c ? c < 0 : x.value(QStringLiteral("key")).toString() < y.value(QStringLiteral("key")).toString();
    });
    m_items = list;
    Q_EMIT itemsChanged();
}

void TrayHost::activate(const QString &key, QWindow *window, const QPointF &position)
{
    TrayItem *item = m_byAddress.value(key);
    if (!item || !window)
        return;
    if (item->description().value(QStringLiteral("menuOnly")).toBool()) {
        openMenu(key, window, position);
        return;
    }
    const QPoint at = window->mapToGlobal(position).toPoint();
    // Indicator icons (Spotify, say) have a menu and nothing to activate.
    const auto open = [this, key, window = QPointer<QWindow>(window), position, at, item = QPointer<TrayItem>(item)] {
        if (item)
            item->call(QStringLiteral("Activate"), {at.x(), at.y()}, [this, key, window, position] { openMenu(key, window, position); });
    };
    if (!KWindowSystem::isPlatformWayland()) {
        open();
        return;
    }
    // On Wayland an app can only come forward with a token from the program that was clicked.
    auto *token = new QFutureWatcher<QString>(this);
    connect(token, &QFutureWatcher<QString>::finished, this, [token, open, item = QPointer<TrayItem>(item)] {
        token->deleteLater();
        if (item && token->future().resultCount())
            item->call(QStringLiteral("ProvideXdgActivationToken"), {token->result()});
        open();
    });
    token->setFuture(KWaylandExtras::xdgActivationToken(window, KWaylandExtras::lastInputSerial(window), {}));
}

void TrayHost::secondaryActivate(const QString &key, QWindow *window, const QPointF &position)
{
    if (TrayItem *item = m_byAddress.value(key); item && window) {
        const QPoint at = window->mapToGlobal(position).toPoint();
        item->call(QStringLiteral("SecondaryActivate"), {at.x(), at.y()});
    }
}

void TrayHost::openMenu(const QString &key, QWindow *window, const QPointF &position)
{
    TrayItem *item = m_byAddress.value(key);
    if (!item || !window)
        return;
    const QPoint at = window->mapToGlobal(position).toPoint();
    if (item->menuPath().isEmpty())
        item->call(QStringLiteral("ContextMenu"), {at.x(), at.y()});
    else
        (new TrayMenu(item->service(), item->menuPath()))->open(window, at);
}

void TrayHost::scroll(const QString &key, int delta)
{
    if (TrayItem *item = m_byAddress.value(key))
        item->call(QStringLiteral("Scroll"), {delta, QStringLiteral("vertical")});
}
