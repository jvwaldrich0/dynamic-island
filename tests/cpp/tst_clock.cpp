#include "clocklink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>
#include <ctime>

static const QString Name = QStringLiteral("test.WaldrichClock");

static double bootNow()
{
    timespec t;
    clock_gettime(CLOCK_BOOTTIME, &t);
    return double(t.tv_sec) * 1000 + double(t.tv_nsec / 1000000);
}

// Answers like Waldrich Clock.
class FakeClock : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichClock")

public:
    QJsonObject state;
    QStringList log;
    void say(const QJsonObject &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Clock"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State() { return QString::fromUtf8(QJsonDocument(state).toJson()); }
    Q_SCRIPTABLE QString SetTimer(const QString &json)
    {
        log << QStringLiteral("set ") + json;
        return QStringLiteral("new");
    }
    Q_SCRIPTABLE QString StartPomodoro(const QString &json)
    {
        log << QStringLiteral("pomodoro ") + json;
        return QStringLiteral("new");
    }
    Q_SCRIPTABLE void PauseTimer(const QString &id) { log << QStringLiteral("pause ") + id; }
    Q_SCRIPTABLE void Stop(const QString &id) { log << QStringLiteral("stop ") + id; }
    Q_SCRIPTABLE void AddTime(const QString &id, qlonglong ms) { log << QStringLiteral("add %1 %2").arg(id).arg(ms); }
};

class TestClock : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void followsTheClock()
    {
        auto bus = QDBusConnection::sessionBus();
        ClockLink link(nullptr, Name);
        QSignalSpy changed(&link, &ClockLink::changed);
        QTest::qWait(50);
        QVERIFY(!link.linked());

        FakeClock clock;
        clock.state = {{QStringLiteral("settings"), QJsonObject{{QStringLiteral("snooze"), 5}}}};
        QVERIFY(bus.registerObject(QStringLiteral("/Clock"), &clock, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_VERIFY(link.linked());
        QCOMPARE(link.snoozeMinutes(), 5);

        const double end = bootNow() + 60000;
        clock.say({{QStringLiteral("timers"), QJsonArray{QJsonObject{{QStringLiteral("id"), QStringLiteral("a")}, {QStringLiteral("state"), QStringLiteral("running")}, {QStringLiteral("end"), end}}}},
                   {QStringLiteral("rings"), QJsonArray{QJsonObject{{QStringLiteral("id"), QStringLiteral("r")}, {QStringLiteral("snoozed"), false}}, QJsonObject{{QStringLiteral("id"), QStringLiteral("later")}, {QStringLiteral("snoozed"), true}}}}});
        QTRY_COMPARE(link.timers().size(), 1);
        const double left = link.timers().at(0).toMap().value(QStringLiteral("endMs")).toDouble() - double(QDateTime::currentMSecsSinceEpoch());
        QVERIFY2(left > 58000 && left < 60100, qPrintable(QString::number(left)));
        QCOMPARE(link.rings().size(), 1);
        QCOMPARE(link.rings().at(0).toMap().value(QStringLiteral("id")).toString(), QStringLiteral("r"));

        link.start(300000);
        link.startPomodoro(25, 5, 15, 4);
        link.act(QStringLiteral("PauseTimer"), QStringLiteral("a"));
        link.act(QStringLiteral("Stop"));
        link.addTime(QStringLiteral("a"), -120000);
        QTRY_COMPARE(clock.log.size(), 5);
        QCOMPARE(clock.log, QStringList({QStringLiteral(R"(set {"length":300000,"once":true,"sound":"marimba","start":true})"),
                                         QStringLiteral(R"(pomodoro {"break":5,"every":4,"longBreak":15,"work":25})"), QStringLiteral("pause a"),
                                         QStringLiteral("stop "), QStringLiteral("add a -120000")}));

        // Uninstalled: nothing of it is left.
        bus.unregisterService(Name);
        QTRY_VERIFY(!link.linked());
        QVERIFY(link.timers().isEmpty() && link.rings().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestClock)
#include "tst_clock.moc"
