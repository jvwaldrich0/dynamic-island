#pragma once

#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QMap>
#include <QObject>
#include <QSet>
#include <QVariantList>
#include <QVariantMap>
#include <qqmlintegration.h>

// BlueZ's GetManagedObjects reply: object path -> interface -> properties.
using BluezInterfaces = QMap<QString, QVariantMap>;
using BluezObjects = QMap<QDBusObjectPath, BluezInterfaces>;

// Reports BlueZ devices connecting and disconnecting, with their battery when they share it,
// and keeps the lists of connected devices, for the panel and the idle pill, and of paired ones, for the addon.
class BluetoothWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Connected devices: [{path, name, icon, battery (-1 when unknown)}], by name.
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // Paired devices, the connected ones first: the same plus connected, busy (on its way in or out)
    // and failed (the last try didn't work).
    Q_PROPERTY(QVariantList paired READ paired NOTIFY pairedChanged)
    // Whether this computer has Bluetooth, and whether it's switched on.
    Q_PROPERTY(bool available READ available NOTIFY pairedChanged)
    Q_PROPERTY(bool powered READ powered NOTIFY pairedChanged)
    // Plasma's window for pairing a new device is installed.
    Q_PROPERTY(bool canPair READ canPair CONSTANT)

public:
    explicit BluetoothWatcher(QObject *parent = nullptr);

    // {name, icon, connected, battery (-1 when unknown)} from org.bluez.Device1 and Battery1 properties.
    static QVariantMap describe(const QVariantMap &device, const QVariantMap &battery, bool connected);
    // The connected devices among BlueZ's objects.
    static QVariantList connectedDevices(const BluezObjects &objects);

    // The paired devices among BlueZ's objects, the connected ones first and then by name.
    static QVariantList pairedDevices(const BluezObjects &objects);

    QVariantList devices() const { return m_devices; }
    QVariantList paired() const { return m_shown; }
    bool available() const { return !m_adapters.isEmpty(); }
    bool powered() const { return m_powered; }
    bool canPair() const;
    // Connects a paired device, or disconnects it.
    Q_INVOKABLE void toggle(const QString &path);
    Q_INVOKABLE void setPowered(bool on);
    Q_INVOKABLE void pair();
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void deviceChanged(const QVariantMap &device);
    void devicesChanged();
    void pairedChanged();

private Q_SLOTS:
    void onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated, const QDBusMessage &message);

    void onObjectsChanged();

private:
    void report(const QString &path, bool connected);
    void show(const QVariantList &paired, const QStringList &adapters, bool powered);
    QVariantList m_devices;
    // As BlueZ gives them, and with busy and failed.
    QVariantList m_paired, m_shown;
    QStringList m_adapters;
    bool m_powered = false;
    QSet<QString> m_busy, m_failed;
};
