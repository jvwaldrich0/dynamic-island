#include "bluetoothwatcher.h"
#include "kdeconnect.h"
#include "virtualdesktops.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QSignalSpy>
#include <QTest>

struct Desktop {
    int place = 0;
    QString id, name;
    bool operator==(const Desktop &other) const { return place == other.place && id == other.id && name == other.name; }
};
Q_DECLARE_METATYPE(Desktop)
QDBusArgument &operator<<(QDBusArgument &arg, const Desktop &d)
{
    arg.beginStructure();
    arg << d.place << d.id << d.name;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, Desktop &d)
{
    arg.beginStructure();
    arg >> d.place >> d.id >> d.name;
    arg.endStructure();
    return arg;
}

class FakeKWin : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KWin.VirtualDesktopManager")
    Q_PROPERTY(QList<Desktop> desktops MEMBER desktops)
    Q_PROPERTY(QString current READ current WRITE setCurrent)
public:
    explicit FakeKWin(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QList<Desktop> desktops{{1, QStringLiteral("b"), QStringLiteral("Mail")}, {0, QStringLiteral("a"), QStringLiteral("Work")}, {2, QStringLiteral("c"), QStringLiteral("Play")}};
    QString current() const { return m_current; }
    void setCurrent(const QString &id)
    {
        m_current = id;
        Q_EMIT currentChanged(id);
    }
Q_SIGNALS:
    void currentChanged(const QString &id);
    void desktopRemoved(const QString &id);
    void desktopCreated(const QString &id, const Desktop &desktop);
    void desktopDataChanged(const QString &id, const Desktop &desktop);

private:
    QString m_current = QStringLiteral("a");
};

class FakeDaemon : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kdeconnect.daemon")
public:
    explicit FakeDaemon(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QStringList ids;
public Q_SLOTS:
    QStringList devices(bool onlyReachable, bool onlyPaired) { return !onlyReachable && onlyPaired ? ids : QStringList(); }
Q_SIGNALS:
    void deviceListChanged();
};
class FakeDevice : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kdeconnect.device")
    Q_PROPERTY(QString name MEMBER name)
    Q_PROPERTY(QString type MEMBER type)
    Q_PROPERTY(bool isReachable MEMBER reachable)
public:
    explicit FakeDevice(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QString name, type = QStringLiteral("phone");
    bool reachable = true;
    QStringList plugins;
public Q_SLOTS:
    QStringList loadedPlugins() { return plugins; }
Q_SIGNALS:
    void reachableChanged(bool reachable);
};
class FakeBattery : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kdeconnect.device.battery")
    Q_PROPERTY(int charge MEMBER charge)
    Q_PROPERTY(bool isCharging MEMBER charging)
public:
    explicit FakeBattery(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    int charge = 80;
    bool charging = false;
Q_SIGNALS:
    void refreshed(bool isCharging, int charge);
};
class FakeRing : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kdeconnect.device.findmyphone")
public:
    explicit FakeRing(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    int rings = 0;
public Q_SLOTS:
    void ring() { ++rings; }
};
class FakeClipboard : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kdeconnect.device.clipboard")
public:
    explicit FakeClipboard(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    int sent = 0;
public Q_SLOTS:
    void sendClipboard() { ++sent; }
};
class FakeShare : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kdeconnect.device.share")
public:
    explicit FakeShare(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QStringList urls;
public Q_SLOTS:
    void shareUrls(const QStringList &list) { urls = list; }
};

// BlueZ, with one adapter and one device on it.
class FakeBluez : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.DBus.ObjectManager")
public:
    explicit FakeBluez(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    bool powered = true, connected = false;
public Q_SLOTS:
    BluezObjects GetManagedObjects()
    {
        const QString device = QStringLiteral("org.bluez.Device1");
        return {
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0")), {{QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Powered"), powered}}}}},
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0/a")), {{device, {{QStringLiteral("Alias"), QStringLiteral("Buds")}, {QStringLiteral("Paired"), true}, {QStringLiteral("Connected"), connected}}}}},
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0/z")), {{device, {{QStringLiteral("Alias"), QStringLiteral("A neighbour's")}, {QStringLiteral("Paired"), false}}}}},
        };
    }
};
class FakeAdapter : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.Adapter1")
    Q_PROPERTY(bool Powered READ powered WRITE setPowered)
public:
    FakeAdapter(QObject *parent, FakeBluez *bluez) : QDBusAbstractAdaptor(parent), m_bluez(bluez) {}
    bool powered() const { return m_bluez->powered; }
    void setPowered(bool on) { m_bluez->powered = on; }

private:
    FakeBluez *m_bluez;
};
class FakeBluetoothDevice : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.Device1")
public:
    FakeBluetoothDevice(QObject *parent, FakeBluez *bluez) : QDBusAbstractAdaptor(parent), m_bluez(bluez) {}
    bool near = true;
public Q_SLOTS:
    void Connect(const QDBusMessage &message)
    {
        if (near)
            m_bluez->connected = true;
        else
            QDBusConnection(QStringLiteral("bluez")).send(message.createErrorReply(QStringLiteral("org.bluez.Error.Failed"), QStringLiteral("Page Timeout")));
        message.setDelayedReply(!near);
    }
    void Disconnect() { m_bluez->connected = false; }

private:
    FakeBluez *m_bluez;
};

class TestServices : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase()
    {
        // BlueZ is on the system bus: the private one stands in for that too.
        qputenv("DBUS_SYSTEM_BUS_ADDRESS", qgetenv("DBUS_SESSION_BUS_ADDRESS"));
        qDBusRegisterMetaType<Desktop>();
        qDBusRegisterMetaType<QList<Desktop>>();
    }

    void desktops()
    {
        VirtualDesktops watched;
        // Without KWin there is nothing, and nothing breaks.
        watched.setEnabled(true);
        QTest::qWait(50);
        QVERIFY(watched.desktops().isEmpty());
        watched.step(1);

        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("kwin"));
        QObject object;
        auto *kwin = new FakeKWin(&object);
        QVERIFY(bus.registerObject(QStringLiteral("/VirtualDesktopManager"), &object));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.KWin")));
        const auto names = [&] {
            QStringList out;
            for (const QVariant &d : watched.desktops())
                out << d.toMap().value(QStringLiteral("name")).toString();
            return out.join(QLatin1Char(' '));
        };
        // It started after the island; in KWin's order, not the list's.
        QTRY_COMPARE(names(), QStringLiteral("Work Mail Play"));
        QCOMPARE(watched.current(), QStringLiteral("a"));

        watched.activate(QStringLiteral("c"));
        QTRY_COMPARE(watched.current(), QStringLiteral("c"));
        QCOMPARE(kwin->current(), QStringLiteral("c"));
        // The ends don't wrap.
        watched.step(1);
        QTest::qWait(50);
        QCOMPARE(kwin->current(), QStringLiteral("c"));
        watched.step(-1);
        QTRY_COMPARE(watched.current(), QStringLiteral("b"));

        kwin->desktops[0].name = QStringLiteral("Post");
        Q_EMIT kwin->desktopDataChanged(QStringLiteral("b"), kwin->desktops[0]);
        QTRY_COMPARE(names(), QStringLiteral("Work Post Play"));
        kwin->desktops.append({3, QStringLiteral("d"), QStringLiteral("New")});
        Q_EMIT kwin->desktopCreated(QStringLiteral("d"), kwin->desktops.last());
        QTRY_COMPARE(names(), QStringLiteral("Work Post Play New"));
        kwin->desktops.removeAt(1);
        Q_EMIT kwin->desktopRemoved(QStringLiteral("a"));
        QTRY_COMPARE(names(), QStringLiteral("Post Play New"));

        watched.setEnabled(false);
        QVERIFY(watched.desktops().isEmpty());
        Q_EMIT kwin->desktopRemoved(QStringLiteral("a"));
        QTest::qWait(50);
        QVERIFY(watched.desktops().isEmpty());
    }

    void bluetooth()
    {
        BluetoothWatcher none;
        QTest::qWait(50);
        QVERIFY(!none.available());

        qDBusRegisterMetaType<BluezInterfaces>();
        qDBusRegisterMetaType<BluezObjects>();
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("bluez"));
        QObject root, hci, buds;
        auto *bluez = new FakeBluez(&root);
        new FakeAdapter(&hci, bluez);
        auto *device = new FakeBluetoothDevice(&buds, bluez);
        QVERIFY(bus.registerObject(QStringLiteral("/"), &root));
        QVERIFY(bus.registerObject(QStringLiteral("/org/bluez/hci0"), &hci));
        QVERIFY(bus.registerObject(QStringLiteral("/org/bluez/hci0/a"), &buds));
        QVERIFY(bus.registerService(QStringLiteral("org.bluez")));

        BluetoothWatcher watcher;
        const QString path = QStringLiteral("/org/bluez/hci0/a");
        const auto is = [&](const char *key) { return watcher.paired().value(0).toMap().value(QLatin1String(key)).toBool(); };
        // Only the paired one.
        QTRY_COMPARE(watcher.paired().size(), 1);
        QVERIFY(watcher.available() && watcher.powered() && !is("connected"));

        watcher.toggle(path);
        QVERIFY(is("busy"));
        QTRY_VERIFY(is("connected") && !is("busy"));
        QTRY_COMPARE(watcher.devices().size(), 1);
        watcher.toggle(path);
        QTRY_VERIFY(!is("connected") && !is("busy"));

        device->near = false;
        watcher.toggle(path);
        QTRY_VERIFY(is("failed") && !is("busy"));
        // Not one of ours.
        watcher.toggle(QStringLiteral("/org/bluez/hci0/z"));
        QCOMPARE(watcher.paired().size(), 1);

        watcher.setPowered(false);
        QTRY_VERIFY(!watcher.powered());
        QVERIFY(!bluez->powered && watcher.available());
    }

    void phones()
    {
        KdeConnect connect;
        connect.setEnabled(true);
        // Nobody on the bus has that name, nor can it be started.
        QTRY_VERIFY(!connect.available());

        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("kdeconnect"));
        QObject root, phone, battery, ring, clipboard, share, tablet;
        auto *daemon = new FakeDaemon(&root);
        daemon->ids = {QStringLiteral("p1"), QStringLiteral("t1")};
        auto *device = new FakeDevice(&phone);
        device->name = QStringLiteral("Phone");
        device->plugins = {QStringLiteral("kdeconnect_battery"), QStringLiteral("kdeconnect_findmyphone"), QStringLiteral("kdeconnect_share")};
        auto *charge = new FakeBattery(&battery);
        auto *bell = new FakeRing(&ring);
        auto *clip = new FakeClipboard(&clipboard);
        auto *shared = new FakeShare(&share);
        auto *away = new FakeDevice(&tablet);
        away->name = QStringLiteral("Tablet");
        away->reachable = false;
        away->plugins = device->plugins;
        const QString path = QStringLiteral("/modules/kdeconnect");
        QVERIFY(bus.registerObject(path, &root));
        QVERIFY(bus.registerObject(path + QStringLiteral("/devices/p1"), &phone));
        QVERIFY(bus.registerObject(path + QStringLiteral("/devices/p1/battery"), &battery));
        QVERIFY(bus.registerObject(path + QStringLiteral("/devices/p1/findmyphone"), &ring));
        QVERIFY(bus.registerObject(path + QStringLiteral("/devices/p1/clipboard"), &clipboard));
        QVERIFY(bus.registerObject(path + QStringLiteral("/devices/p1/share"), &share));
        QVERIFY(bus.registerObject(path + QStringLiteral("/devices/t1"), &tablet));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.kdeconnect")));

        const auto value = [&](int i, const char *key) { return connect.devices().value(i).toMap().value(QString::fromLatin1(key)); };
        QTRY_COMPARE(connect.devices().size(), 2);
        QVERIFY(connect.available());
        QCOMPARE(value(0, "name").toString(), QStringLiteral("Phone"));
        QCOMPARE(value(0, "battery").toInt(), 80);
        // Only what the device has on.
        QCOMPARE(value(0, "actions").toStringList(), QStringList({QStringLiteral("ring"), QStringLiteral("file")}));
        QCOMPARE(value(1, "reachable").toBool(), false);
        QCOMPARE(value(1, "battery").toInt(), -1);
        QCOMPARE(value(1, "actions").toStringList(), QStringList());

        charge->charge = 81;
        charge->charging = true;
        Q_EMIT charge->refreshed(true, 81);
        QTRY_COMPARE(value(0, "battery").toInt(), 81);
        QCOMPARE(value(0, "charging").toBool(), true);

        connect.run(QStringLiteral("p1"), QStringLiteral("ring"));
        QTRY_COMPARE(bell->rings, 1);
        connect.run(QStringLiteral("p1"), QStringLiteral("clipboard"));
        QTRY_COMPARE(clip->sent, 1);
        connect.sendFiles(QStringLiteral("p1"), {QStringLiteral("file:///tmp/a%20b.png")});
        QTRY_COMPARE(shared->urls, QStringList(QStringLiteral("file:///tmp/a%20b.png")));

        device->reachable = false;
        Q_EMIT device->reachableChanged(false);
        QTRY_COMPARE(value(0, "reachable").toBool(), false);

        // The daemon goes: no devices, but it's still installed.
        QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kdeconnect")));
        QTRY_VERIFY(connect.devices().isEmpty());
        QVERIFY(connect.available());
    }
};

QTEST_MAIN(TestServices)
#include "tst_services.moc"
