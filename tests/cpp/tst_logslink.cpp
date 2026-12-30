#include "logslink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichLogs");

// Answers like the service of Waldrich Logs.
class FakeLogs : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichLogs")

public:
    QByteArray state = "{}";
    QStringList log;
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Logs"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
    Q_SCRIPTABLE void Open(bool user, const QString &unit) { log << (user ? QStringLiteral("user ") : QStringLiteral("system ")) + unit; }
    Q_SCRIPTABLE void Forget() { log << QStringLiteral("forget"); }
};

class TestLogsLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsWhatFailed()
    {
        auto bus = QDBusConnection::sessionBus();
        LogsLink link(nullptr, Name);
        QSignalSpy changed(&link, &LogsLink::changed);
        QTest::qWait(50);
        QVERIFY(link.failures().isEmpty());
        FakeLogs logs;
        // What was there before is in the list, and isn't news.
        logs.state = R"({"notices":true,"failures":[{"user":false,"unit":"old.service","old":true,"seen":false,"times":1,"at":0}]})";
        QVERIFY(bus.registerObject(QStringLiteral("/Logs"), &logs, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_COMPARE(link.failures().size(), 1);
        QCOMPARE(link.fresh(), 0);

        logs.say(R"({"failures":[{"user":true,"unit":"b.service","old":false,"seen":false},{"unit":"c.service","old":false,"seen":true},{"unit":"old.service","old":true,"seen":false}]})");
        QTRY_COMPARE(link.fresh(), 1);
        QCOMPARE(link.failures().size(), 3);
        QCOMPARE(link.failures().at(0).toMap().value(QStringLiteral("unit")).toString(), QStringLiteral("b.service"));
        const auto before = changed.size();
        logs.say(logs.state); // the same again
        QTRY_COMPARE(logs.asked, 3);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);

        link.open(true, QStringLiteral("b.service"));
        link.forget();
        QTRY_COMPARE(logs.log, QStringList({QStringLiteral("user b.service"), QStringLiteral("forget")}));
        logs.say("not JSON");
        QTRY_VERIFY(link.failures().isEmpty());

        logs.say(R"({"failures":[{"unit":"d.service"}]})");
        QTRY_COMPARE(link.fresh(), 1);
        bus.unregisterService(Name); // uninstalled: nothing of it is left
        QTRY_VERIFY(link.failures().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestLogsLink)
#include "tst_logslink.moc"
