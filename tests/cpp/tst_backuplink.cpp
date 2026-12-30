#include "backuplink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichBackup");

// Answers like the service of Waldrich Backup.
class FakeBackup : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichBackup")

public:
    QByteArray state = "{}";
    QStringList log;
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Backup"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
    Q_SCRIPTABLE void Backup() { log << QStringLiteral("backup"); }
    Q_SCRIPTABLE void Stop() { log << QStringLiteral("stop"); }
};

// And like its window.
class FakeWindow : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichBackup.Window")

public:
    QStringList log;

public Q_SLOTS:
    Q_SCRIPTABLE void Show(const QString &page) { log << page; }
};

class TestBackupLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsHowItIs()
    {
        auto bus = QDBusConnection::sessionBus();
        BackupLink link(nullptr, Name);
        QSignalSpy changed(&link, &BackupLink::changed);
        const auto at = [&](const char *name) { return link.state().value(QLatin1String(name)); };
        QTest::qWait(50);
        QVERIFY(link.state().isEmpty());
        FakeBackup backup;
        backup.state = R"({"made":true,"good":1766500000000,"late":true,"say":"There is no recent backup","waits":"disk","waitsSay":"Not connected","target":"Blue disk","percent":-1,"job":{}})";
        QVERIFY(bus.registerObject(QStringLiteral("/Backup"), &backup, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_COMPARE(at("made").toBool(), true);
        QCOMPARE(at("good").toDouble(), 1766500000000.0);
        QCOMPARE(at("late").toBool(), true);
        QCOMPARE(at("say").toString(), QStringLiteral("There is no recent backup"));
        QCOMPARE(at("target").toString(), QStringLiteral("Blue disk"));
        QCOMPARE(at("waitsSay").toString(), QStringLiteral("Not connected"));
        QCOMPARE(at("kind").toString(), QString());

        backup.say(R"({"made":true,"good":1766500000000,"target":"Blue disk","percent":40,"job":{"kind":"backup","bytes":4000000000,"total":10000000000,"item":"private.txt"}})");
        QTRY_COMPARE(at("kind").toString(), QStringLiteral("backup"));
        QCOMPARE(at("percent").toInt(), 40);
        QCOMPARE(at("total").toDouble(), 1e10); // more than an int holds
        QCOMPARE(at("late").toBool(), false);
        const auto before = changed.size();
        backup.say(backup.state); // the same again
        QTRY_COMPARE(backup.asked, 3);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);

        link.stop();
        link.backup();
        QTRY_COMPARE(backup.log, QStringList({QStringLiteral("stop"), QStringLiteral("backup")}));
        FakeWindow window;
        QVERIFY(bus.registerObject(QStringLiteral("/Window"), &window, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name + QStringLiteral(".Window")));
        link.open(QStringLiteral("restore"));
        QTRY_COMPARE(window.log, QStringList(QStringLiteral("restore")));
        backup.say("not JSON");
        QTRY_VERIFY(link.state().isEmpty());

        backup.say(R"({"made":true})");
        QTRY_COMPARE(at("made").toBool(), true);
        QCOMPARE(at("percent").toInt(), -1);
        bus.unregisterService(Name); // uninstalled: nothing of it is left
        QTRY_VERIFY(link.state().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestBackupLink)
#include "tst_backuplink.moc"
