#include "networklink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichNetwork");

// Answers like the service of Waldrich Network.
class FakeNetwork : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichNetwork")

public:
    QByteArray state = "{}";
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Network"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
};

// And like its window.
class FakeWindow : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichNetwork.Window")

public:
    QStringList log;

public Q_SLOTS:
    Q_SCRIPTABLE void Show(const QString &page) { log << page; }
};

class TestNetworkLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsWhoIsNew()
    {
        auto bus = QDBusConnection::sessionBus();
        NetworkLink link(nullptr, Name);
        QSignalSpy changed(&link, &NetworkLink::changed);
        QTest::qWait(50);
        QVERIFY(!link.installed());
        FakeWindow window;
        QVERIFY(bus.registerObject(QStringLiteral("/Window"), &window, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name + QStringLiteral(".Window")));
        link.refresh();
        QVERIFY(link.installed()); // the app is there, and its service is off
        QCOMPARE(link.fresh(), QStringList());

        FakeNetwork network;
        QVERIFY(bus.registerObject(QStringLiteral("/Network"), &network, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_COMPARE(network.asked, 1);
        network.say(R"({"watching":["Home"],"fresh":[{"text":"Espressif Inc. \u00b7 192.0.2.50","at":1766500000000},{"at":5},{"text":"Of an unknown maker \u00b7 192.0.2.51","at":1}]})");
        QTRY_COMPARE(link.fresh(), QStringList({QStringLiteral("Espressif Inc. \u00b7 192.0.2.50"), QStringLiteral("Of an unknown maker \u00b7 192.0.2.51")}));
        const auto before = changed.size();
        network.say(network.state); // the same again
        QTRY_COMPARE(network.asked, 3);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);

        QByteArray many = "{\"fresh\":[{\"text\":\"" + QByteArray(5000, 'x') + "\"}";
        for (int i = 0; i < 100; ++i)
            many += ",{\"text\":\"y\"}";
        network.say(many + "]}");
        QTRY_COMPARE(link.fresh().size(), 50);
        QCOMPARE(link.fresh().first().size(), 200);
        link.open(QStringLiteral("devices"));
        QTRY_COMPARE(window.log, QStringList(QStringLiteral("devices")));
        network.say("not JSON");
        QTRY_VERIFY(link.fresh().isEmpty());

        network.say(R"({"fresh":[{"text":"z"}]})");
        QTRY_COMPARE(link.fresh().size(), 1);
        bus.unregisterService(Name); // turned off: nobody is new any more
        QTRY_VERIFY(link.fresh().isEmpty());
        QVERIFY(link.installed());
        bus.unregisterService(Name + QStringLiteral(".Window"));
        link.refresh();
        QVERIFY(!link.installed());
    }
};

QTEST_GUILESS_MAIN(TestNetworkLink)
#include "tst_networklink.moc"
