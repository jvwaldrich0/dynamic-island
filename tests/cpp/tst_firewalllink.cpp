#include "firewalllink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDateTime>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichFirewall");

// Answers like the service of Waldrich Firewall.
class FakeFirewall : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichFirewall")

public:
    QByteArray state = "{}";
    QString answer;
    QStringList log;
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Firewall"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
    Q_SCRIPTABLE QString Turn(bool on)
    {
        log << (on ? QStringLiteral("on") : QStringLiteral("off"));
        return answer;
    }
    Q_SCRIPTABLE QString Keep()
    {
        log << QStringLiteral("keep");
        return answer;
    }
    Q_SCRIPTABLE QString Undo()
    {
        log << QStringLiteral("undo");
        return answer;
    }
};

// And like its window.
class FakeWindow : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichFirewall.Window")

public:
    QStringList log;

public Q_SLOTS:
    Q_SCRIPTABLE void Show(const QString &page) { log << page; }
};

class TestFirewallLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsWhetherItProtects()
    {
        auto bus = QDBusConnection::sessionBus();
        FirewallLink link(nullptr, Name);
        QSignalSpy changed(&link, &FirewallLink::changed);
        const auto at = [&](const char *name) { return link.state().value(QLatin1String(name)); };
        QTest::qWait(50);
        QVERIFY(link.state().isEmpty());
        FakeFirewall wall;
        wall.state = R"({"known":true,"installed":true,"answers":true,"set":true,"on":true,"works":true,"said":"","count":3,"blocked":{"port":22,"udp":false,"from":"<b>192.0.2.7","service":"SSH","at":1766500000000}})";
        QVERIFY(bus.registerObject(QStringLiteral("/Firewall"), &wall, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_VERIFY(at("works").toBool());
        QCOMPARE(at("until").toDouble(), 0.0);
        const QVariantMap blocked = at("blocked").toMap();
        QCOMPARE(blocked.value(QStringLiteral("port")).toInt(), 22);
        QCOMPARE(blocked.value(QStringLiteral("from")).toString(), QStringLiteral("<b>192.0.2.7"));
        QCOMPARE(blocked.value(QStringLiteral("at")).toDouble(), 1766500000000.0);

        const auto before = changed.size();
        wall.say(wall.state); // the same again
        QTRY_COMPARE(wall.asked, 2);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);

        const double now = QDateTime::currentMSecsSinceEpoch();
        wall.say(R"({"known":true,"installed":true,"answers":true,"on":true,"works":true,"blocked":{},"trial":{"left":15000,"mine":true,"on":true}})");
        QTRY_VERIFY(at("until").toDouble() > 0);
        QVERIFY(qAbs(at("until").toDouble() - now - 15000) < 2000);
        QVERIFY(at("mine").toBool() && !at("blocked").isValid());

        wall.say("{\"known\":true,\"installed\":true,\"on\":true,\"said\":\"" + QByteArray(5000, 'a') + "\"}");
        QTRY_COMPARE(at("said").toString().size(), 400);
        QVERIFY(!at("works").toBool());
        wall.say(R"({"known":false,"installed":true,"on":true,"works":true})"); // it doesn't know yet: say nothing
        QTRY_VERIFY(link.state().isEmpty());
        wall.say(R"({"known":true,"on":true})");
        QTRY_VERIFY(!link.state().isEmpty());
        wall.say("not JSON");
        QTRY_VERIFY(link.state().isEmpty());
        wall.say(R"({"known":true,"on":true})");
        QTRY_VERIFY(!link.state().isEmpty());
        bus.unregisterService(Name); // stopped or uninstalled
        QTRY_VERIFY(link.state().isEmpty());
    }

    void asks()
    {
        auto bus = QDBusConnection::sessionBus();
        FakeFirewall wall;
        FakeWindow window;
        QVERIFY(bus.registerObject(QStringLiteral("/Firewall"), &wall, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerObject(QStringLiteral("/Window"), &window, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name) && bus.registerService(Name + QStringLiteral(".Window")));
        FirewallLink link(nullptr, Name);
        wall.answer = QStringLiteral("trial");
        link.turn(true);
        QVERIFY(link.asking());
        link.turn(true); // a second click, while the password is being typed
        QTRY_VERIFY(!link.asking());
        link.keep();
        QTRY_VERIFY(!link.asking());
        link.undo();
        QTRY_VERIFY(!link.asking());
        QCOMPARE(wall.log, QStringList({QStringLiteral("on"), QStringLiteral("keep"), QStringLiteral("undo")}));
        QVERIFY(window.log.isEmpty());
        wall.answer = QStringLiteral("window"); // never turned on before: its window asks which networks are home
        link.turn(true);
        QTRY_COMPARE(window.log, QStringList(QStringLiteral("firewall")));
        link.open(QStringLiteral("rules"));
        QTRY_COMPARE(window.log.size(), 2);
    }
};

QTEST_GUILESS_MAIN(TestFirewallLink)
#include "tst_firewalllink.moc"
