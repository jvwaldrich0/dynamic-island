#include "bluetoothwatcher.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

namespace
{
const QString kBluez = QStringLiteral("org.bluez");
const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kDevice = QStringLiteral("org.bluez.Device1");
const QString kAdapter = QStringLiteral("org.bluez.Adapter1");
const QString kPairing = QStringLiteral("bluedevil-wizard");
}

BluetoothWatcher::BluetoothWatcher(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<BluezInterfaces>();
    qDBusRegisterMetaType<BluezObjects>();
    // An empty path matches every device.
    QDBusConnection::systemBus().connect(kBluez, QString(), kProps, QStringLiteral("PropertiesChanged"), this,
                                         SLOT(onPropertiesChanged(QString, QVariantMap, QStringList, QDBusMessage)));
    // Devices paired, removed, or their battery interface coming and going.
    const QString om = QStringLiteral("org.freedesktop.DBus.ObjectManager");
    QDBusConnection::systemBus().connect(kBluez, QStringLiteral("/"), om, QStringLiteral("InterfacesAdded"), this, SLOT(onObjectsChanged()));
    QDBusConnection::systemBus().connect(kBluez, QStringLiteral("/"), om, QStringLiteral("InterfacesRemoved"), this, SLOT(onObjectsChanged()));
    refresh();
}

void BluetoothWatcher::onObjectsChanged()
{
    refresh();
}

void BluetoothWatcher::refresh()
{
    auto msg = QDBusMessage::createMethodCall(kBluez, QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects"));
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call] {
        call->deleteLater();
        const QDBusPendingReply<BluezObjects> reply = *call;
        const QVariantList list = reply.isValid() ? connectedDevices(reply.value()) : QVariantList();
        if (list != m_devices) {
            m_devices = list;
            Q_EMIT devicesChanged();
        }
        QStringList adapters;
        bool powered = false;
        const BluezObjects objects = reply.isValid() ? reply.value() : BluezObjects();
        for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
            const auto adapter = it.value().constFind(kAdapter);
            if (adapter == it.value().cend())
                continue;
            adapters.append(it.key().path());
            powered = powered || adapter->value(QStringLiteral("Powered")).toBool();
        }
        show(pairedDevices(objects), adapters, powered);
    });
}

void BluetoothWatcher::show(const QVariantList &paired, const QStringList &adapters, bool powered)
{
    QVariantList shown;
    for (const QVariant &d : paired) {
        QVariantMap device = d.toMap();
        const QString path = device.value(QStringLiteral("path")).toString();
        // It got in on its own after all.
        if (device.value(QStringLiteral("connected")).toBool())
            m_failed.remove(path);
        device.insert(QStringLiteral("busy"), m_busy.contains(path));
        device.insert(QStringLiteral("failed"), m_failed.contains(path));
        shown.append(device);
    }
    m_paired = paired;
    if (shown == m_shown && adapters == m_adapters && powered == m_powered)
        return;
    m_shown = shown;
    m_adapters = adapters;
    m_powered = powered;
    Q_EMIT pairedChanged();
}

QVariantList BluetoothWatcher::pairedDevices(const BluezObjects &objects)
{
    QList<QVariantMap> found;
    for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
        const QVariantMap device = it.value().value(kDevice);
        if (!device.value(QStringLiteral("Paired")).toBool())
            continue;
        QVariantMap d = describe(device, it.value().value(QStringLiteral("org.bluez.Battery1")), device.value(QStringLiteral("Connected")).toBool());
        d.insert(QStringLiteral("path"), it.key().path());
        found.append(d);
    }
    std::sort(found.begin(), found.end(), [](const QVariantMap &a, const QVariantMap &b) {
        const bool first = a.value(QStringLiteral("connected")).toBool();
        if (first != b.value(QStringLiteral("connected")).toBool())
            return first;
        return a.value(QStringLiteral("name")).toString().localeAwareCompare(b.value(QStringLiteral("name")).toString()) < 0;
    });
    return QVariantList(found.cbegin(), found.cend());
}

void BluetoothWatcher::toggle(const QString &path)
{
    bool known = false, connected = false;
    for (const QVariant &d : std::as_const(m_paired)) {
        if (d.toMap().value(QStringLiteral("path")).toString() != path)
            continue;
        known = true;
        connected = d.toMap().value(QStringLiteral("connected")).toBool();
    }
    if (!known || m_busy.contains(path))
        return;
    m_busy.insert(path);
    m_failed.remove(path);
    show(m_paired, m_adapters, m_powered);
    const auto msg = QDBusMessage::createMethodCall(kBluez, path, kDevice, connected ? QStringLiteral("Disconnect") : QStringLiteral("Connect"));
    // A device that's off or far takes BlueZ longer to give up on than the usual 25 seconds.
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 60000), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, path, connected] {
        call->deleteLater();
        m_busy.remove(path);
        if (call->isError() && !connected)
            m_failed.insert(path);
        show(m_paired, m_adapters, m_powered);
        refresh();
    });
}

void BluetoothWatcher::setPowered(bool on)
{
    for (const QString &adapter : std::as_const(m_adapters)) {
        auto msg = QDBusMessage::createMethodCall(kBluez, adapter, kProps, QStringLiteral("Set"));
        msg << kAdapter << QStringLiteral("Powered") << QVariant::fromValue(QDBusVariant(on));
        auto *call = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
        connect(call, &QDBusPendingCallWatcher::finished, this, [this, call] {
            call->deleteLater();
            refresh();
        });
    }
}

bool BluetoothWatcher::canPair() const
{
    static const bool there = !QStandardPaths::findExecutable(kPairing).isEmpty();
    return there;
}

void BluetoothWatcher::pair()
{
    QProcess::startDetached(kPairing, {});
}

QVariantList BluetoothWatcher::connectedDevices(const BluezObjects &objects)
{
    QList<QVariantMap> found;
    for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
        const QVariantMap device = it.value().value(QStringLiteral("org.bluez.Device1"));
        if (device.isEmpty() || !device.value(QStringLiteral("Connected")).toBool())
            continue;
        QVariantMap d = describe(device, it.value().value(QStringLiteral("org.bluez.Battery1")), true);
        d.remove(QStringLiteral("connected"));
        d.insert(QStringLiteral("path"), it.key().path());
        found.append(d);
    }
    std::sort(found.begin(), found.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return a.value(QStringLiteral("name")).toString().localeAwareCompare(b.value(QStringLiteral("name")).toString()) < 0;
    });
    QVariantList out;
    for (const QVariantMap &d : found)
        out.append(d);
    return out;
}

void BluetoothWatcher::onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &, const QDBusMessage &message)
{
    // Strength of signal and the like change all the time, and aren't shown.
    const auto any = [&](std::initializer_list<const char *> keys) {
        return std::any_of(keys.begin(), keys.end(), [&](const char *key) { return changed.contains(QLatin1String(key)); });
    };
    if (interface == QLatin1String("org.bluez.Battery1") || (interface == kAdapter && any({"Powered"}))
        || (interface == kDevice && !any({"Connected"}) && any({"Paired", "Alias", "Icon"}))) {
        refresh();
        return;
    }
    if (interface != QLatin1String("org.bluez.Device1") || !changed.contains(QStringLiteral("Connected")))
        return;
    // The list follows connections; the battery arrives a moment later and refreshes again.
    refresh();
    QTimer::singleShot(3000, this, &BluetoothWatcher::refresh);
    const bool connected = changed.value(QStringLiteral("Connected")).toBool();
    const QString path = message.path();
    // Battery1 shows up a moment after the connection, so give it time.
    QTimer::singleShot(connected ? 2500 : 0, this, [this, path, connected] { report(path, connected); });
}

void BluetoothWatcher::report(const QString &path, bool connected)
{
    // By value: the battery lookup runs after this call (and the timer that made it) is gone.
    auto getAll = [path](const QString &iface) {
        auto msg = QDBusMessage::createMethodCall(kBluez, path, kProps, QStringLiteral("GetAll"));
        msg << iface;
        return QDBusConnection::systemBus().asyncCall(msg);
    };
    auto *device = new QDBusPendingCallWatcher(getAll(QStringLiteral("org.bluez.Device1")), this);
    connect(device, &QDBusPendingCallWatcher::finished, this, [=, this] {
        device->deleteLater();
        const QVariantMap props = QDBusPendingReply<QVariantMap>(*device).value();
        auto *battery = new QDBusPendingCallWatcher(getAll(QStringLiteral("org.bluez.Battery1")), this);
        connect(battery, &QDBusPendingCallWatcher::finished, this, [=, this] {
            battery->deleteLater();
            Q_EMIT deviceChanged(describe(props, QDBusPendingReply<QVariantMap>(*battery).value(), connected));
        });
    });
}

QVariantMap BluetoothWatcher::describe(const QVariantMap &device, const QVariantMap &battery, bool connected)
{
    const QString alias = device.value(QStringLiteral("Alias")).toString();
    return {
        {QStringLiteral("name"), alias.isEmpty() ? device.value(QStringLiteral("Name")).toString() : alias},
        {QStringLiteral("icon"), device.value(QStringLiteral("Icon"), QStringLiteral("bluetooth")).toString()},
        {QStringLiteral("connected"), connected},
        {QStringLiteral("battery"), battery.contains(QStringLiteral("Percentage")) ? battery.value(QStringLiteral("Percentage")).toInt() : -1},
    };
}
