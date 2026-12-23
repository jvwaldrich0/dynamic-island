#include "networkcontrol.h"
#include "proxysettings.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVirtualObject>
#include <QRegularExpression>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

namespace
{
const QString kNm = QStringLiteral("org.freedesktop.NetworkManager");
const QString kRoot = QStringLiteral("/org/freedesktop/NetworkManager");
QString at(const char *path) { return kRoot + QLatin1Char('/') + QLatin1String(path); }
QVariant object(const QString &path) { return QVariant::fromValue(QDBusObjectPath(path)); }
QString s(const char *text) { return QString::fromLatin1(text); }
}

// A NetworkManager with a Wi-Fi adapter, a network port and two saved VPNs. It answers at once; what
// happens to a connection afterwards is up to the test.
class FakeNm : public QObject
{
    Q_OBJECT
public:
    NmObjects objects;
    QMap<QString, NmSettings> saved;
    QStringList calls;
    NmSettings added;
    bool refuse = false;
    int next = 1;

    QVariantMap &props(const QString &path, const QString &interface) { return objects[QDBusObjectPath(path)][interface]; }
    void point(const char *name, const char *ssid, int strength, uint rsn)
    {
        props(at(name), kNm + s(".AccessPoint")) = {{s("Ssid"), QByteArray(ssid)}, {s("Strength"), QVariant::fromValue(uchar(strength))},
                                                    {s("Flags"), rsn ? 1u : 0u}, {s("WpaFlags"), 0u}, {s("RsnFlags"), rsn}};
        QList<QDBusObjectPath> list = props(at("wifi"), kNm + s(".Device.Wireless")).value(s("AccessPoints")).value<QList<QDBusObjectPath>>();
        list.append(QDBusObjectPath(at(name)));
        props(at("wifi"), kNm + s(".Device.Wireless")).insert(s("AccessPoints"), QVariant::fromValue(list));
    }
    void save(const QString &path, const NmSettings &settings)
    {
        saved[path] = settings;
        props(path, kNm + s(".Settings.Connection")) = {{s("Unsaved"), false}};
    }
    FakeNm()
    {
        props(kRoot, kNm) = {{s("WirelessEnabled"), true}, {s("WirelessHardwareEnabled"), true}, {s("Connectivity"), 4u}};
        props(at("wifi"), kNm + s(".Device")) = {{s("DeviceType"), 2u}, {s("State"), 30u}, {s("Interface"), s("wlan0")}, {s("ActiveConnection"), object(s("/"))}};
        props(at("wifi"), kNm + s(".Device.Wireless")) = {{s("LastScan"), qlonglong(1)}, {s("ActiveAccessPoint"), object(s("/"))}};
        props(at("port"), kNm + s(".Device")) = {{s("DeviceType"), 1u}, {s("State"), 30u}, {s("Interface"), s("eth0")}, {s("ActiveConnection"), object(s("/"))}};
        props(at("port"), kNm + s(".Device.Wired")) = {{s("Carrier"), true}, {s("Speed"), 1000u}};
        // Docker's, which isn't NetworkManager's to touch.
        props(at("veth"), kNm + s(".Device")) = {{s("DeviceType"), 1u}, {s("State"), 10u}, {s("Interface"), s("veth0")}};
        point("ap1", "Home", 40, 0x100);
        point("ap2", "Home", 90, 0x100);
        point("ap3", "Café", 70, 0);
        point("ap4", "Office", 60, 0x200);
        point("ap5", "New", 50, 0x100);
        point("ap6", "", 99, 0);
        save(at("s/home"), {{s("connection"), {{s("id"), s("Home")}, {s("type"), s("802-11-wireless")}, {s("timestamp"), qulonglong(5)}}}, {s("802-11-wireless"), {{s("ssid"), QByteArray("Home")}}}});
        save(at("s/far"), {{s("connection"), {{s("id"), s("Far")}, {s("type"), s("802-11-wireless")}}}, {s("802-11-wireless"), {{s("ssid"), QByteArray("Far")}}}});
        save(at("s/wg"), {{s("connection"), {{s("id"), s("Tunnel")}, {s("type"), s("wireguard")}}}});
        save(at("s/ovpn"), {{s("connection"), {{s("id"), s("Company")}, {s("type"), s("vpn")}}}, {s("vpn"), {{s("service-type"), s("org.freedesktop.NetworkManager.openvpn")}}}});
    }
    // An object or its state changed.
    void tell()
    {
        auto msg = QDBusMessage::createSignal(s("/org/freedesktop"), s("org.freedesktop.DBus.ObjectManager"), s("InterfacesAdded"));
        msg << object(kRoot) << QVariant::fromValue(NmSettings());
        QDBusConnection(s("nm")).send(msg);
    }
    void state(const QString &active, uint state)
    {
        props(active, kNm + s(".Connection.Active")).insert(s("State"), state);
        tell();
    }
    void end(const QString &active)
    {
        objects.remove(QDBusObjectPath(active));
        for (auto &o : objects) {
            for (auto &i : o) {
                if (i.value(s("ActiveConnection")).value<QDBusObjectPath>().path() == active)
                    i.insert(s("ActiveConnection"), object(s("/")));
            }
        }
        tell();
    }
    QString begin(const QString &connection, const QString &device)
    {
        const QString active = at("a/") + QString::number(next++);
        props(active, kNm + s(".Connection.Active")) = {{s("Connection"), object(connection)}, {s("State"), 1u}, {s("Type"), saved.value(connection).value(s("connection")).value(s("type")).toString()},
                                                       {s("Ip4Config"), object(at("ip"))}};
        if (device != s("/"))
            props(device, kNm + s(".Device")).insert(s("ActiveConnection"), object(active));
        tell();
        return active;
    }
};

class FakeObjects : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.DBus.ObjectManager")
public:
    explicit FakeObjects(QObject *parent, FakeNm *nm) : QDBusAbstractAdaptor(parent), m_nm(nm) {}
public Q_SLOTS:
    NmObjects GetManagedObjects() { return m_nm->objects; }
private:
    FakeNm *m_nm;
};

class FakeManager : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.NetworkManager")
    Q_PROPERTY(bool WirelessEnabled READ wifi WRITE setWifi)
public:
    explicit FakeManager(QObject *parent, FakeNm *nm) : QDBusAbstractAdaptor(parent), m_nm(nm) {}
    bool wifi() const { return m_nm->props(kRoot, kNm).value(s("WirelessEnabled")).toBool(); }
    void setWifi(bool on)
    {
        m_nm->props(kRoot, kNm).insert(s("WirelessEnabled"), on);
        m_nm->tell();
    }
public Q_SLOTS:
    QDBusObjectPath ActivateConnection(const QDBusObjectPath &connection, const QDBusObjectPath &device, const QDBusObjectPath &point, const QDBusMessage &message)
    {
        m_nm->calls << s("activate ") + connection.path().section(QLatin1Char('/'), -1) + QLatin1Char(' ') + device.path().section(QLatin1Char('/'), -1) + QLatin1Char(' ')
                + point.path().section(QLatin1Char('/'), -1);
        if (m_nm->refuse) {
            QDBusConnection(s("nm")).send(message.createErrorReply(s("org.freedesktop.NetworkManager.UnknownConnection"), s("no")));
            return QDBusObjectPath(s("/"));
        }
        return QDBusObjectPath(m_nm->begin(connection.path(), device.path()));
    }
    QDBusObjectPath AddAndActivateConnection(const NmSettings &settings, const QDBusObjectPath &device, const QDBusObjectPath &point, QDBusObjectPath &active)
    {
        m_nm->calls << s("add ") + point.path().section(QLatin1Char('/'), -1);
        m_nm->added = settings;
        const QString path = at("s/new") + QString::number(m_nm->next++);
        m_nm->save(path, settings);
        active = QDBusObjectPath(m_nm->begin(path, device.path()));
        return QDBusObjectPath(path);
    }
    void DeactivateConnection(const QDBusObjectPath &active)
    {
        m_nm->calls << s("deactivate");
        m_nm->end(active.path());
    }
private:
    FakeNm *m_nm;
};

class FakeRadio : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.NetworkManager.Device.Wireless")
public:
    explicit FakeRadio(QObject *parent, FakeNm *nm) : QDBusAbstractAdaptor(parent), m_nm(nm) {}
public Q_SLOTS:
    void RequestScan(const QVariantMap &, const QDBusMessage &message)
    {
        m_nm->calls << s("scan");
        if (m_nm->refuse)
            QDBusConnection(s("nm")).send(message.createErrorReply(s("org.freedesktop.NetworkManager.Device.NotAllowed"), s("too soon")));
    }
private:
    FakeNm *m_nm;
};

// Every saved connection, on one object tree.
class FakeSaved : public QDBusVirtualObject
{
    Q_OBJECT
public:
    explicit FakeSaved(FakeNm *nm) : m_nm(nm) {}
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.member() == s("GetSettings")) {
            connection.send(message.createReply(QVariant::fromValue(m_nm->saved.value(message.path()))));
            return true;
        }
        if (message.member() != s("Delete"))
            return false;
        m_nm->calls << s("delete ") + message.path().section(QLatin1Char('/'), -1).remove(QRegularExpression(s("\\d+$")));
        m_nm->saved.remove(message.path());
        m_nm->objects.remove(QDBusObjectPath(message.path()));
        const auto objects = m_nm->objects;
        for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
            if (it->value(kNm + s(".Connection.Active")).value(s("Connection")).value<QDBusObjectPath>().path() == message.path())
                m_nm->end(it.key().path());
        }
        m_nm->tell();
        connection.send(message.createReply());
        return true;
    }
private:
    FakeNm *m_nm;
};

class TestNetwork : public QObject
{
    Q_OBJECT

    static QVariantMap find(const QVariantList &list, const QString &name)
    {
        for (const QVariant &v : list) {
            if (v.toMap().value(s("name")).toString() == name)
                return v.toMap();
        }
        return {};
    }
    static bool is(const QVariantList &list, const char *name, const char *key) { return find(list, QString::fromUtf8(name)).value(s(key)).toBool(); }

private Q_SLOTS:
    void initTestCase()
    {
        // The made-up NetworkManager is on the private session bus.
        qputenv("DBUS_SYSTEM_BUS_ADDRESS", qgetenv("DBUS_SESSION_BUS_ADDRESS"));
        qDBusRegisterMetaType<NmSettings>();
        qDBusRegisterMetaType<NmObjects>();
    }

    void security()
    {
        QCOMPARE(NetworkControl::security(0, 0, 0), s("open"));
        QCOMPARE(NetworkControl::security(1, 0, 0), s("other"));
        QCOMPARE(NetworkControl::security(1, 0x100, 0x100), s("password"));
        QCOMPARE(NetworkControl::security(1, 0, 0x400), s("password"));
        QCOMPARE(NetworkControl::security(1, 0, 0x200), s("other"));
        QCOMPARE(NetworkControl::security(0, 0, 0x800), s("open"));
        // A router with both takes the older one, for NetworkManager to pick.
        QCOMPARE(NetworkControl::keyType(0, 0x500), s("wpa-psk"));
        QCOMPARE(NetworkControl::keyType(0, 0x400), s("sae"));
        QCOMPARE(NetworkControl::keyType(0, 0x800), s("owe"));
        QCOMPARE(NetworkControl::keyType(0, 0), QString());
    }

    void vpnFiles()
    {
        QCOMPARE(NetworkControl::vpnFileType(s("a.conf"), "[Interface]\nPrivateKey = x\n[Peer]\n"), s("wireguard"));
        QCOMPARE(NetworkControl::vpnFileType(s("a.ovpn"), "dev tun\n"), s("openvpn"));
        QCOMPARE(NetworkControl::vpnFileType(s("a.conf"), "# work\nclient\nremote vpn.example 1194\n"), s("openvpn"));
        QCOMPARE(NetworkControl::vpnFileType(s("a.conf"), "[General]\nx=1\n"), QString());
    }

    void network()
    {
        NetworkControl none;
        QTest::qWait(50);
        QVERIFY(!none.available() && !none.hasWifi() && none.wifi().isEmpty());

        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, s("nm"));
        FakeNm nm;
        QObject root, manager, radio;
        FakeSaved saved(&nm);
        new FakeObjects(&root, &nm);
        new FakeManager(&manager, &nm);
        new FakeRadio(&radio, &nm);
        QVERIFY(bus.registerObject(s("/org/freedesktop"), &root));
        QVERIFY(bus.registerObject(kRoot, &manager));
        QVERIFY(bus.registerObject(at("wifi"), &radio));
        QVERIFY(bus.registerVirtualObject(at("s"), &saved, QDBusConnection::SubPath));
        QVERIFY(bus.registerService(kNm));
        nm.props(at("ip"), kNm + s(".IP4Config")) = {{s("AddressData"), QVariant::fromValue(QList<QVariantMap>{{{s("address"), s("192.0.2.7")}, {s("prefix"), 24u}}})}};

        // It started after us.
        QTRY_VERIFY(none.available());

        NetworkControl net;
        QTRY_COMPARE(net.vpns().size(), 2);
        QVERIFY(net.available() && net.hasWifi() && net.wifiOn() && !net.wifiBlocked());
        QCOMPARE(net.internet(), s("full"));
        QCOMPARE(net.way(), QString());
        // Saved ones first, then by signal; out of reach last. One for each name, with the best signal.
        QStringList names;
        for (const QVariant &v : net.wifi())
            names << v.toMap().value(s("name")).toString();
        QCOMPARE(names, (QStringList{s("Home"), QString::fromUtf8("Café"), s("Office"), s("New"), s("Far")}));
        QCOMPARE(find(net.wifi(), s("Home")).value(s("strength")).toInt(), 90);
        QCOMPARE(find(net.wifi(), s("Far")).value(s("strength")).toInt(), -1);
        QVERIFY(is(net.wifi(), "Home", "known") && !is(net.wifi(), "New", "known"));
        QCOMPARE(net.wired().size(), 1);

        // A saved one, to its nearest access point.
        net.toggleWifi(s("Home"));
        QVERIFY(is(net.wifi(), "Home", "busy"));
        QTRY_VERIFY(nm.calls.contains(s("activate home wifi ap2")));
        nm.state(at("a/1"), 2);
        QTRY_VERIFY(is(net.wifi(), "Home", "connected") && !is(net.wifi(), "Home", "busy"));
        QCOMPARE(net.way(), s("wifi"));
        QCOMPARE(find(net.wifi(), s("Home")).value(s("address")).toString(), s("192.0.2.7"));
        net.toggleWifi(s("Home"));
        QTRY_VERIFY(!is(net.wifi(), "Home", "connected"));
        QVERIFY(!is(net.wifi(), "Home", "failed"));

        // It doesn't get in.
        net.toggleWifi(s("Home"));
        QTRY_VERIFY(nm.objects.contains(QDBusObjectPath(at("a/2"))));
        QTest::qWait(300);
        nm.end(at("a/2"));
        QTRY_VERIFY(is(net.wifi(), "Home", "failed") && !is(net.wifi(), "Home", "busy"));
        nm.refuse = true;
        net.toggleWifi(s("Home"));
        QVERIFY(!is(net.wifi(), "Home", "failed"));
        QTRY_VERIFY(is(net.wifi(), "Home", "failed"));
        // Too soon after another search: over at once.
        net.scan();
        QVERIFY(net.scanning());
        QTRY_VERIFY(!net.scanning());
        nm.refuse = false;
        net.scan();
        QTRY_COMPARE(nm.calls.count(s("scan")), 2);
        QTest::qWait(50);
        QVERIFY(net.scanning());
        nm.props(at("wifi"), kNm + s(".Device.Wireless")).insert(s("LastScan"), qlonglong(2));
        nm.tell();
        QTRY_VERIFY(!net.scanning());

        // An open one needs no question.
        net.toggleWifi(QString::fromUtf8("Café"));
        QVERIFY(net.prompt().isEmpty());
        QTRY_VERIFY(nm.calls.contains(s("add ap3")));
        QVERIFY(!nm.added.contains(s("802-11-wireless-security")));
        QTRY_VERIFY(is(net.wifi(), "Café", "known"));
        net.forgetWifi(QString::fromUtf8("Café"));
        QTRY_VERIFY(!is(net.wifi(), "Café", "known"));
        QTRY_VERIFY(!is(net.wifi(), "Café", "busy") && !is(net.wifi(), "Café", "failed"));

        // A new one, with the wrong password first.
        nm.calls.clear();
        net.toggleWifi(s("New"));
        QCOMPARE(net.prompt().value(s("name")).toString(), s("New"));
        QCOMPARE(net.prompt().value(s("minimum")).toInt(), 8);
        QVERIFY(nm.calls.isEmpty());
        net.join(s("wrong password"));
        QVERIFY(net.prompt().isEmpty() && is(net.wifi(), "New", "busy"));
        QTRY_VERIFY(nm.calls.contains(s("add ap5")));
        QCOMPARE(nm.added.value(s("802-11-wireless-security")).value(s("psk")).toString(), s("wrong password"));
        QCOMPARE(nm.added.value(s("802-11-wireless-security")).value(s("key-mgmt")).toString(), s("wpa-psk"));
        QVERIFY(nm.added.value(s("connection")).value(s("permissions")).toStringList().value(0).startsWith(s("user:")));
        QTest::qWait(300);
        const auto device = [&](uint now, uint before, uint reason) {
            auto msg = QDBusMessage::createSignal(at("wifi"), kNm + s(".Device"), s("StateChanged"));
            msg << now << before << reason;
            bus.send(msg);
        };
        // On the way in it asks for the saved key first, which says nothing.
        device(60, 40, 0);
        QTest::qWait(50);
        QVERIFY(net.prompt().isEmpty());
        device(60, 50, 0);
        QTRY_VERIFY(net.prompt().value(s("wrong")).toBool());
        QTRY_VERIFY(nm.calls.contains(s("delete new")));
        QTRY_VERIFY(!is(net.wifi(), "New", "known") && !is(net.wifi(), "New", "busy"));
        net.join(s("right password"));
        QTRY_VERIFY(is(net.wifi(), "New", "known"));
        nm.state(at("a/") + QString::number(nm.next - 1), 2);
        QTRY_VERIFY(is(net.wifi(), "New", "connected"));
        // Later trouble with it is Plasma's to ask about: the network stays saved.
        device(60, 50, 0);
        QTest::qWait(50);
        QVERIFY(net.prompt().isEmpty() && nm.calls.count(s("delete new")) == 1);

        // The cable comes first.
        const QString port = at("port");
        net.toggleWired(port);
        QTRY_VERIFY(nm.calls.contains(s("activate  port ")));
        nm.state(at("a/") + QString::number(nm.next - 1), 2);
        QTRY_COMPARE(net.way(), s("wired"));
        net.toggleWired(port);
        QTRY_COMPARE(net.way(), s("wifi"));
        nm.props(port, kNm + s(".Device.Wired")).insert(s("Carrier"), false);
        nm.tell();
        QTRY_VERIFY(!is(net.wired(), "eth0", "plugged"));
        nm.calls.clear();
        net.toggleWired(port);
        QTest::qWait(50);
        QVERIFY(nm.calls.isEmpty());

        // VPNs, by name.
        QCOMPARE(net.vpns().value(0).toMap().value(s("kind")).toString(), s("OpenVPN"));
        QCOMPARE(net.vpns().value(1).toMap().value(s("kind")).toString(), s("WireGuard"));
        net.toggleVpn(at("s/wg"));
        QTRY_VERIFY(nm.calls.contains(s("activate wg  ")));
        nm.state(at("a/") + QString::number(nm.next - 1), 2);
        QTRY_VERIFY(is(net.vpns(), "Tunnel", "connected"));
        net.toggleVpn(at("s/wg"));
        QTRY_VERIFY(!is(net.vpns(), "Tunnel", "connected"));
        // Only VPNs.
        nm.calls.clear();
        net.toggleVpn(at("s/home"));
        net.forgetVpn(at("s/home"));
        net.forgetVpn(at("s/ovpn"));
        QTRY_COMPARE(net.vpns().size(), 1);
        QCOMPARE(nm.calls, QStringList{s("delete ovpn")});
        // Another program's tunnel is only shown.
        for (const auto &[id, type] : {std::pair{s("tailscale0"), s("tun")}, std::pair{s("wt0"), s("wireguard")}}) {
            const QString path = at("s/") + id;
            nm.save(path, {{s("connection"), {{s("id"), id}, {s("type"), type}}}});
            nm.props(path, kNm + s(".Settings.Connection")).insert(s("Flags"), 0xbu);
            nm.state(nm.begin(path, s("/")), 2);
        }
        QTRY_VERIFY(is(net.vpns(), "tailscale0", "external") && is(net.vpns(), "wt0", "external"));
        QVERIFY(!is(net.vpns(), "Tunnel", "external"));
        nm.calls.clear();
        net.toggleVpn(at("s/wt0"));
        net.forgetVpn(at("s/wt0"));
        QTest::qWait(50);
        QVERIFY(nm.calls.isEmpty());

        net.setWifiOn(false);
        QTRY_VERIFY(!net.wifiOn() && net.wifi().isEmpty());
        net.scan();
        QVERIFY(!net.scanning());
        QVERIFY(bus.unregisterService(kNm));
        QTRY_VERIFY(!net.available() && net.vpns().isEmpty() && !net.hasWifi());
    }

    void notAVpnFile()
    {
        QTemporaryDir dir;
        QFile file(dir.filePath(s("notes.conf")));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("hello\n");
        file.close();
        NetworkControl net;
        QSignalSpy done(&net, &NetworkControl::imported);
        net.importVpn(QUrl::fromLocalFile(file.fileName()));
        QCOMPARE(done.size(), 1);
        QCOMPARE(net.importError(), s("notes.conf isn't a WireGuard or OpenVPN file."));
        net.chooseVpn();
        QVERIFY(net.importError().isEmpty());
    }

    void proxy()
    {
        QCOMPARE(ProxySettings::fromKde(s("http://proxy.example 8080")), s("proxy.example:8080"));
        QCOMPARE(ProxySettings::fromKde(s("http://proxy.example:8080/")), s("proxy.example:8080"));
        QCOMPARE(ProxySettings::toKde(s("proxy.example:8080"), s("http")), s("http://proxy.example 8080"));
        QCOMPARE(ProxySettings::toKde(QString(), s("http")), QString());
        QVERIFY(ProxySettings::valid(s("127.0.0.1:1080")) && ProxySettings::valid(s("[::1]:1080")) && ProxySettings::valid(s("http://a.b:80")));
        QVERIFY(!ProxySettings::valid(s("proxy.example")) && !ProxySettings::valid(s("a:99999")) && !ProxySettings::valid(s("a b:80")) && !ProxySettings::valid(QString()));

        QTemporaryDir dir;
        const QString path = dir.filePath(s("kioslaverc"));
        ProxySettings proxy(path, nullptr), other(path, nullptr);
        QCOMPARE(proxy.mode(), s("off"));
        QVERIFY(!proxy.turnOn());
        proxy.useManual(s("proxy.example:8080"), s("127.0.0.1:1080"), s("localhost, .lan"));
        const auto saved = [&](const char *key) {
            const KConfig config(path, KConfig::SimpleConfig);
            return KConfigGroup(&config, s("Proxy Settings")).readEntry(key, QString());
        };
        QCOMPARE(saved("ProxyType"), s("1"));
        QCOMPARE(saved("httpProxy"), s("http://proxy.example 8080"));
        QCOMPARE(saved("httpsProxy"), s("http://proxy.example 8080"));
        QCOMPARE(saved("socksProxy"), s("socks://127.0.0.1 1080"));
        // The others are told, System Settings among them.
        QTRY_COMPARE(other.mode(), s("manual"));
        QCOMPARE(other.except(), s("localhost, .lan"));
        proxy.turnOff();
        QCOMPARE(proxy.mode(), s("off"));
        QCOMPARE(proxy.http(), s("proxy.example:8080"));
        QVERIFY(proxy.turnOn());
        QCOMPARE(proxy.mode(), s("manual"));
        proxy.useAutomatic(s("http://proxy.example/wpad.dat"));
        QCOMPARE(saved("ProxyType"), s("2"));
        QCOMPARE(proxy.script(), s("http://proxy.example/wpad.dat"));
        proxy.useAutomatic(QString());
        QCOMPARE(saved("ProxyType"), s("3"));
        QCOMPARE(proxy.mode(), s("auto"));
        QCOMPARE(proxy.script(), QString());
    }
};

QTEST_GUILESS_MAIN(TestNetwork)
#include "tst_network.moc"
