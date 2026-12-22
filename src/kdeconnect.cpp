#include "kdeconnect.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QFileDialog>
#include <QUrl>

#include <memory>

namespace
{
const QString kService = QStringLiteral("org.kde.kdeconnect");
const QString kRoot = QStringLiteral("/modules/kdeconnect");
const QString kDaemon = QStringLiteral("org.kde.kdeconnect.daemon");
const QString kDevice = QStringLiteral("org.kde.kdeconnect.device");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");

QString devicePath(const QString &id) { return kRoot + QStringLiteral("/devices/") + id; }
}

KdeConnect::KdeConnect(QObject *parent)
    : QObject(parent)
    , m_watcher(kService, QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForOwnerChange)
{
    m_soon.setSingleShot(true);
    m_soon.setInterval(150);
    connect(&m_soon, &QTimer::timeout, this, &KdeConnect::reload);
    connect(&m_watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &owner) {
        if (!owner.isEmpty()) {
            soon();
        } else if (m_enabled) {
            // Asking would start it again, and someone may have just closed it.
            ++m_request;
            m_soon.stop();
            set(true, {});
        }
    });
}

void KdeConnect::listen(bool on)
{
    auto bus = QDBusConnection::sessionBus();
    const auto follow = [&](const QString &path, const QString &interface, const char *signal) {
        const QString name = QString::fromLatin1(signal);
        if (on)
            bus.connect(kService, path, interface, name, this, SLOT(soon()));
        else
            bus.disconnect(kService, path, interface, name, this, SLOT(soon()));
    };
    for (const char *signal : {"deviceAdded", "deviceRemoved", "deviceVisibilityChanged", "deviceListChanged"})
        follow(kRoot, kDaemon, signal);
    // Of any device.
    for (const char *signal : {"reachableChanged", "pairStateChanged", "nameChanged", "pluginsChanged"})
        follow(QString(), kDevice, signal);
    follow(QString(), kDevice + QStringLiteral(".battery"), "refreshed");
}

void KdeConnect::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    listen(on);
    if (on) {
        reload();
    } else {
        ++m_request;
        m_soon.stop();
        set(true, {});
    }
    Q_EMIT enabledChanged();
}

void KdeConnect::soon()
{
    if (m_enabled)
        m_soon.start();
}

// done gets nothing on an error.
void KdeConnect::call(const QString &path, const QString &interface, const QString &method, const QVariantList &args, Done done)
{
    auto msg = QDBusMessage::createMethodCall(kService, path, interface, method);
    msg.setArguments(args);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, done] {
        watcher->deleteLater();
        const QDBusMessage reply = watcher->reply();
        if (done)
            done(reply.type() == QDBusMessage::ReplyMessage ? reply.arguments().value(0) : QVariant());
    });
}

void KdeConnect::set(bool available, const QVariantList &devices)
{
    if (available == m_available && devices == m_devices)
        return;
    m_available = available;
    m_devices = devices;
    Q_EMIT changed();
}

void KdeConnect::reload()
{
    const int request = ++m_request;
    // The bus starts the daemon for this if it isn't running yet.
    call(kRoot, kDaemon, QStringLiteral("devices"), {false, true}, [this, request](const QVariant &answer) {
        if (request != m_request)
            return;
        if (!answer.isValid()) {
            set(false, {});
            return;
        }
        const QStringList ids = answer.toStringList();
        if (ids.isEmpty()) {
            set(true, {});
            return;
        }
        struct Round {
            QVariantList devices;
            int left;
        };
        auto round = std::make_shared<Round>(Round{QVariantList(ids.size()), int(ids.size())});
        for (int i = 0; i < ids.size(); ++i) {
            const QString id = ids.at(i);
            const auto finish = [this, request, round, i](const QVariantMap &device) {
                round->devices[i] = device;
                if (--round->left == 0 && request == m_request)
                    set(true, round->devices);
            };
            call(devicePath(id), kProperties, QStringLiteral("GetAll"), {kDevice}, [this, id, finish](const QVariant &all) {
                const auto properties = qdbus_cast<QVariantMap>(all);
                QVariantMap device{
                    {QStringLiteral("id"), id},
                    {QStringLiteral("name"), properties.value(QStringLiteral("name"))},
                    {QStringLiteral("type"), properties.value(QStringLiteral("type"))},
                    {QStringLiteral("reachable"), properties.value(QStringLiteral("isReachable")).toBool()},
                    {QStringLiteral("battery"), -1},
                    {QStringLiteral("charging"), false},
                    {QStringLiteral("actions"), QStringList()},
                };
                if (!properties.value(QStringLiteral("isReachable")).toBool()) {
                    finish(device);
                    return;
                }
                call(devicePath(id), kDevice, QStringLiteral("loadedPlugins"), {}, [this, id, finish, device](const QVariant &answer) mutable {
                    const QStringList plugins = answer.toStringList();
                    QStringList actions;
                    if (plugins.contains(QLatin1String("kdeconnect_findmyphone")))
                        actions << QStringLiteral("ring");
                    if (plugins.contains(QLatin1String("kdeconnect_clipboard")))
                        actions << QStringLiteral("clipboard");
                    if (plugins.contains(QLatin1String("kdeconnect_share")))
                        actions << QStringLiteral("file");
                    device[QStringLiteral("actions")] = actions;
                    if (!plugins.contains(QLatin1String("kdeconnect_battery"))) {
                        finish(device);
                        return;
                    }
                    call(devicePath(id) + QStringLiteral("/battery"), kProperties, QStringLiteral("GetAll"),
                         {kDevice + QStringLiteral(".battery")}, [finish, device](const QVariant &all) mutable {
                        const auto battery = qdbus_cast<QVariantMap>(all);
                        const int charge = battery.value(QStringLiteral("charge"), -1).toInt();
                        // A desktop computer has the plugin but no battery.
                        const bool there = battery.value(QStringLiteral("hasBattery"), true).toBool() && charge >= 0;
                        device[QStringLiteral("battery")] = there ? charge : -1;
                        device[QStringLiteral("charging")] = there && battery.value(QStringLiteral("isCharging")).toBool();
                        finish(device);
                    });
                });
            });
        }
    });
}

void KdeConnect::run(const QString &id, const QString &action)
{
    if (action == QLatin1String("ring")) {
        call(devicePath(id) + QStringLiteral("/findmyphone"), kDevice + QStringLiteral(".findmyphone"), QStringLiteral("ring"), {});
    } else if (action == QLatin1String("clipboard")) {
        call(devicePath(id) + QStringLiteral("/clipboard"), kDevice + QStringLiteral(".clipboard"), QStringLiteral("sendClipboard"), {});
    } else if (action == QLatin1String("file")) {
        // A window of its own: the island is a layer-shell surface on Wayland, which can't be its parent.
        auto *dialog = new QFileDialog;
        dialog->setAttribute(Qt::WA_DeleteOnClose);
        dialog->setFileMode(QFileDialog::ExistingFiles);
        dialog->setWindowTitle(QStringLiteral("Send files"));
        connect(this, &QObject::destroyed, dialog, &QObject::deleteLater);
        connect(dialog, &QFileDialog::urlsSelected, this, [this, id](const QList<QUrl> &urls) {
            sendFiles(id, QUrl::toStringList(urls));
        });
        dialog->open();
    }
}

void KdeConnect::sendFiles(const QString &id, const QStringList &urls)
{
    if (!urls.isEmpty())
        call(devicePath(id) + QStringLiteral("/share"), kDevice + QStringLiteral(".share"), QStringLiteral("shareUrls"), {urls});
}
