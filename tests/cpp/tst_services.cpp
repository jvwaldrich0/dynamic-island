#include "bluetoothwatcher.h"
#include "kdeconnect.h"
#include "virtualdesktops.h"
#include "windowtiler.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusPendingCall>
#include <QDBusPendingReply>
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
    bool powered = true, connected = false, discoverable = false, trusted = false;
    // The neighbour's: what BlueZ says of it changes with the search and the pairing.
    bool found = false, paired = false, removed = false;
    QStringList calls;
Q_SIGNALS:
    void InterfacesRemoved(const QDBusObjectPath &path, const QStringList &interfaces);
public Q_SLOTS:
    BluezObjects GetManagedObjects()
    {
        const QString device = QStringLiteral("org.bluez.Device1");
        QVariantMap other{{QStringLiteral("Alias"), QStringLiteral("A neighbour's")}, {QStringLiteral("Name"), QStringLiteral("A neighbour's")}, {QStringLiteral("Paired"), paired}, {QStringLiteral("Connected"), paired && connected}};
        QVariantMap nameless{{QStringLiteral("Alias"), QStringLiteral("AA-BB")}};
        if (found) {
            other.insert(QStringLiteral("RSSI"), -60);
            nameless.insert(QStringLiteral("RSSI"), -60);
        }
        if (removed)
            return {{QDBusObjectPath(QStringLiteral("/org/bluez/hci0")), {{QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Powered"), powered}}}}}};
        return {
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0/n")), {{device, nameless}}},
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0")), {{QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Powered"), powered}, {QStringLiteral("Discoverable"), discoverable}, {QStringLiteral("Alias"), QStringLiteral("desk")}}}}},
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0/a")), {{device, {{QStringLiteral("Alias"), QStringLiteral("Buds")}, {QStringLiteral("Paired"), true}, {QStringLiteral("Connected"), connected}}}}},
            {QDBusObjectPath(QStringLiteral("/org/bluez/hci0/z")), {{device, other}}},
        };
    }
};
class FakeAdapter : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.Adapter1")
    Q_PROPERTY(bool Powered READ powered WRITE setPowered)
    Q_PROPERTY(bool Discoverable READ discoverable WRITE setDiscoverable)
public:
    FakeAdapter(QObject *parent, FakeBluez *bluez) : QDBusAbstractAdaptor(parent), m_bluez(bluez) {}
    bool powered() const { return m_bluez->powered; }
    void setPowered(bool on) { m_bluez->powered = on; }
    bool discoverable() const { return m_bluez->discoverable; }
    void setDiscoverable(bool on) { m_bluez->discoverable = on; }
public Q_SLOTS:
    void StartDiscovery() { m_bluez->calls << QStringLiteral("start"); m_bluez->found = true; }
    void StopDiscovery() { m_bluez->calls << QStringLiteral("stop"); }
    void RemoveDevice(const QDBusObjectPath &path)
    {
        m_bluez->calls << QStringLiteral("remove ") + path.path();
        m_bluez->removed = true;
    }

private:
    FakeBluez *m_bluez;
};
class FakeAgentManager : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.AgentManager1")
public:
    explicit FakeAgentManager(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QString agent, owner;
public Q_SLOTS:
    void RegisterAgent(const QDBusObjectPath &path, const QString &, const QDBusMessage &message)
    {
        agent = path.path();
        owner = message.service();
    }
    void UnregisterAgent(const QDBusObjectPath &) { agent.clear(); }
};
class FakeBluetoothDevice : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.Device1")
    Q_PROPERTY(bool Trusted READ trusted WRITE setTrusted)
public:
    bool trusted() const { return m_bluez->trusted; }
    void setTrusted(bool on) { m_bluez->trusted = on; }
    // Pair waits here for the test to finish it.
    QDBusMessage pairing;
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
    void Pair(const QDBusMessage &message)
    {
        message.setDelayedReply(true);
        pairing = message;
    }
    void CancelPairing() { m_bluez->calls << QStringLiteral("cancel"); }

private:
    FakeBluez *m_bluez;
};

// Tiling.qml's part.
class FakeTiling : public QObject
{
    Q_OBJECT
public:
    QStringList calls;
    Q_INVOKABLE QVariant began(const QVariant &text) { calls << QStringLiteral("began ") + text.toString(); return true; }
    Q_INVOKABLE QVariant moved(const QVariant &text) { calls << QStringLiteral("moved ") + text.toString(); return false; }
    Q_INVOKABLE QVariant finished(const QVariant &) { return QStringLiteral("{\"x\":1}"); }
    Q_INVOKABLE QVariant act(const QVariant &text) { return text; }
};

class TestServices : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tilerPassesCallsOnAndAnswersBack()
    {
        WindowTiler tiler;
        FakeTiling tiling;
        tiler.setProperty("handler", QVariant::fromValue<QObject *>(&tiling));
        tiler.setEnabled(true);
        const auto call = [](const QString &method, const QString &text) {
            auto m = QDBusMessage::createMethodCall(QStringLiteral("io.github.jvwaldrich0.DynamicIsland.Tiling"), QStringLiteral("/Tiling"),
                                                    QStringLiteral("io.github.jvwaldrich0.DynamicIsland.Tiling"), method);
            m << text;
            return QDBusConnection::sessionBus().call(m, QDBus::BlockWithGui, 2000);
        };
        QCOMPARE(call(QStringLiteral("began"), QStringLiteral("a")).arguments().value(0), QVariant(true));
        QCOMPARE(call(QStringLiteral("moved"), QStringLiteral("b")).arguments().value(0), QVariant(false));
        QCOMPARE(tiling.calls, QStringList({QStringLiteral("began a"), QStringLiteral("moved b")}));
        QCOMPARE(call(QStringLiteral("finished"), QString()).arguments().value(0).toString(), QStringLiteral("{\"x\":1}"));
        QCOMPARE(call(QStringLiteral("act"), QStringLiteral("[]")).arguments().value(0).toString(), QStringLiteral("[]"));
        // Off, there is nothing left to call.
        tiler.setEnabled(false);
        QCOMPARE(call(QStringLiteral("moved"), QStringLiteral("c")).type(), QDBusMessage::ErrorMessage);
        QCOMPARE(tiling.calls.size(), 2);
    }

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
        // Nothing to search with.
        watcher.scan();
        QVERIFY(!watcher.scanning());
    }

    void bluetoothPairing()
    {
        // The other test's connection still owns the name, on a different set of objects.
        QDBusConnection::disconnectFromBus(QStringLiteral("bluez"));
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("bluez2"));
        QObject root, hci, manager, neighbour;
        auto *bluez = new FakeBluez(&root);
        new FakeAdapter(&hci, bluez);
        auto *agents = new FakeAgentManager(&manager);
        auto *device = new FakeBluetoothDevice(&neighbour, bluez);
        const QString path = QStringLiteral("/org/bluez/hci0/z");
        QVERIFY(bus.registerObject(QStringLiteral("/"), &root));
        QVERIFY(bus.registerObject(QStringLiteral("/org/bluez"), &manager));
        QVERIFY(bus.registerObject(QStringLiteral("/org/bluez/hci0"), &hci));
        QVERIFY(bus.registerObject(path, &neighbour));
        QTRY_VERIFY(bus.registerService(QStringLiteral("org.bluez")));

        BluetoothWatcher watcher;
        QTRY_VERIFY(watcher.powered());
        QCOMPARE(watcher.hostName(), QStringLiteral("desk"));
        // Not found by a search of ours, so not one to pair.
        QVERIFY(watcher.nearby().isEmpty());
        watcher.pairDevice(path);
        QVERIFY(!watcher.nearby().size());

        watcher.scan();
        QVERIFY(watcher.scanning());
        // The one without a name is left out.
        QTRY_COMPARE(watcher.nearby().size(), 1);
        const auto near = [&](const char *key) { return watcher.nearby().value(0).toMap().value(QLatin1String(key)); };
        QCOMPARE(near("name").toString(), QStringLiteral("A neighbour's"));

        const auto ask = [&](const QString &method, const QVariantList &args) {
            auto msg = QDBusMessage::createMethodCall(agents->owner, agents->agent, QStringLiteral("org.bluez.Agent1"), method);
            msg.setArguments(args);
            return bus.asyncCall(msg);
        };
        const auto object = [](const QString &p) { return QVariant::fromValue(QDBusObjectPath(p)); };
        const auto kind = [&] { return watcher.prompt().value(QStringLiteral("kind")).toString(); };

        // Refused on the device.
        watcher.pairDevice(path);
        QVERIFY(!watcher.scanning() && near("busy").toBool());
        QTRY_VERIFY(!agents->agent.isEmpty() && device->pairing.type() == QDBusMessage::MethodCallMessage);
        QVERIFY(bluez->calls.contains(QStringLiteral("stop")));
        bus.send(device->pairing.createErrorReply(QStringLiteral("org.bluez.Error.AuthenticationFailed"), QString()));
        QTRY_VERIFY(near("failed").toBool() && !near("busy").toBool());
        QTRY_VERIFY(agents->agent.isEmpty());

        // Cancelled here: it isn't a failure, and the question is refused.
        device->pairing = QDBusMessage();
        watcher.pairDevice(path);
        QTRY_VERIFY(!agents->agent.isEmpty() && device->pairing.type() == QDBusMessage::MethodCallMessage);
        QDBusPendingCall refused = ask(QStringLiteral("RequestConfirmation"), {object(path), 42u});
        QTRY_COMPARE(kind(), QStringLiteral("confirm"));
        QCOMPARE(watcher.prompt().value(QStringLiteral("code")).toString(), QStringLiteral("000042"));
        watcher.cancelPairing();
        QVERIFY(watcher.prompt().isEmpty());
        QTRY_VERIFY(refused.isFinished() && refused.isError());
        QTRY_VERIFY(bluez->calls.contains(QStringLiteral("cancel")));
        bus.send(device->pairing.createErrorReply(QStringLiteral("org.bluez.Error.AuthenticationFailed"), QString()));
        QTRY_VERIFY(!near("busy").toBool());
        QVERIFY(!near("failed").toBool());

        // And one that works, through every kind of question.
        device->pairing = QDBusMessage();
        watcher.pairDevice(path);
        QTRY_VERIFY(!agents->agent.isEmpty() && device->pairing.type() == QDBusMessage::MethodCallMessage);
        // Another device can't slip in.
        QDBusPendingCall other = ask(QStringLiteral("RequestConfirmation"), {object(QStringLiteral("/org/bluez/hci0/a")), 1u});
        QTRY_VERIFY(other.isFinished() && other.isError());
        QVERIFY(watcher.prompt().isEmpty());
        QDBusPendingCall shown = ask(QStringLiteral("DisplayPasskey"), {object(path), 7u, QVariant::fromValue<ushort>(0)});
        QTRY_VERIFY(shown.isFinished() && !shown.isError());
        QCOMPARE(kind(), QStringLiteral("show"));
        QDBusPendingReply<uint> passkey = ask(QStringLiteral("RequestPasskey"), {object(path)});
        QTRY_COMPARE(kind(), QStringLiteral("passkey"));
        watcher.answer(true, QStringLiteral("12ab"));
        QCOMPARE(kind(), QStringLiteral("passkey"));
        watcher.answer(true, QStringLiteral("001234"));
        QTRY_VERIFY(passkey.isFinished());
        QCOMPARE(passkey.value(), 1234u);
        QDBusPendingReply<QString> pin = ask(QStringLiteral("RequestPinCode"), {object(path)});
        QTRY_COMPARE(kind(), QStringLiteral("pin"));
        watcher.answer(true, QStringLiteral("0000"));
        QTRY_VERIFY(pin.isFinished());
        QCOMPARE(pin.value(), QStringLiteral("0000"));
        QDBusPendingCall confirmed = ask(QStringLiteral("RequestConfirmation"), {object(path), 123456u});
        QTRY_COMPARE(kind(), QStringLiteral("confirm"));
        watcher.answer(true);
        QTRY_VERIFY(confirmed.isFinished() && !confirmed.isError());
        bluez->paired = true;
        bus.send(device->pairing.createReply());
        const auto mine = [&] {
            for (const QVariant &d : watcher.paired())
                if (d.toMap().value(QStringLiteral("path")).toString() == path)
                    return d.toMap();
            return QVariantMap();
        };
        QTRY_VERIFY(mine().value(QStringLiteral("connected")).toBool() && !mine().value(QStringLiteral("busy")).toBool());
        QVERIFY(bluez->trusted && watcher.nearby().isEmpty());

        watcher.setDiscoverable(true);
        QTRY_VERIFY(watcher.discoverable());
        // Only a paired device can be forgotten.
        watcher.forget(QStringLiteral("/org/bluez/hci0/n"));
        watcher.forget(path);
        QTRY_VERIFY(bluez->calls.contains(QStringLiteral("remove ") + path));
        QTRY_VERIFY(watcher.paired().isEmpty());
        QVERIFY(!bluez->calls.contains(QStringLiteral("remove /org/bluez/hci0/n")));
        QVERIFY(bus.unregisterService(QStringLiteral("org.bluez")));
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
