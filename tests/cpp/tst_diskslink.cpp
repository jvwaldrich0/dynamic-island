#include "diskslink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichCleaner");

// Answers like the service of Waldrich Cleaner.
class FakeCleaner : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichCleaner")

public:
    QByteArray state = "{}";
    QStringList log;
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Disks"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
    Q_SCRIPTABLE void Open(const QString &path) { log << path; }
    Q_SCRIPTABLE void Look() { log << QStringLiteral("look"); }
};

class TestDisksLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsTheFreeSpace()
    {
        auto bus = QDBusConnection::sessionBus();
        DisksLink link(nullptr, Name);
        QSignalSpy changed(&link, &DisksLink::changed);
        QTest::qWait(50);
        QVERIFY(link.disks().isEmpty());
        QVERIFY(!link.notices()); // without the app the island tells by itself
        FakeCleaner cleaner;
        cleaner.state = R"({"notices":true,"disks":[{"path":"/","name":"Computer","size":500000000000,"free":61000000000,"level":0}]})";
        QVERIFY(bus.registerObject(QStringLiteral("/Disks"), &cleaner, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_COMPARE(link.disks().size(), 1);
        QVERIFY(link.notices());
        QCOMPARE(link.disks().at(0).toMap().value(QStringLiteral("free")).toDouble(), 61e9);

        const auto before = changed.size();
        cleaner.say(cleaner.state); // the same again
        QTRY_COMPARE(cleaner.asked, 2);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);
        cleaner.say(R"({"notices":false,"disks":[{"path":"/","level":1},{"path":"/data"}]})");
        QTRY_COMPARE(link.disks().size(), 2);
        QVERIFY(!link.notices());

        link.look();
        link.open(QStringLiteral("/data"));
        QTRY_COMPARE(cleaner.log, QStringList({QStringLiteral("look"), QStringLiteral("/data")}));
        cleaner.say("not JSON");
        QTRY_VERIFY(link.disks().isEmpty());

        cleaner.say(R"({"notices":true,"disks":[{"path":"/"}]})");
        QTRY_VERIFY(link.notices());
        DisksLink late(nullptr, Name); // at sign-in, before it answers
        QVERIFY(late.notices());
        cleaner.say(R"({"notices":false,"disks":[{"path":"/"}]})");
        QTRY_VERIFY(!late.notices());
        cleaner.say(R"({"notices":true,"disks":[{"path":"/"}]})");
        QTRY_VERIFY(link.notices());
        bus.unregisterService(Name); // uninstalled: nothing of it is left
        QTRY_VERIFY(link.disks().isEmpty());
        QVERIFY(!link.notices());
    }
};

QTEST_GUILESS_MAIN(TestDisksLink)
#include "tst_diskslink.moc"
