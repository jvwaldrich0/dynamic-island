#include "gameslink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichGames");

// Answers like the service of Waldrich Games.
class FakeGames : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichGames")

public:
    QByteArray state = "{}";
    QString answer;
    QStringList log;
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Games"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
    Q_SCRIPTABLE QString Start(const QString &key, const QString &)
    {
        log << key;
        return answer;
    }
    Q_SCRIPTABLE void Choose(const QString &name, bool on) { log << name + (on ? QStringLiteral(" on") : QStringLiteral(" off")); }
};

// And like its window.
class FakeWindow : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichGames.Window")

public:
    QStringList log;

public Q_SLOTS:
    Q_SCRIPTABLE void Show(const QString &page) { log << page; }
};

class TestGamesLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsWhatRuns()
    {
        auto bus = QDBusConnection::sessionBus();
        GamesLink link(nullptr, Name);
        QSignalSpy changed(&link, &GamesLink::changed);
        const auto list = [&](const char *name) { return link.state().value(QLatin1String(name)).toList(); };
        QTest::qWait(50);
        QVERIFY(link.state().isEmpty());
        FakeGames games;
        games.state = R"({"running":[{"key":"steam:620","name":"<b>Two Doors","from":5000000000,"since":1766500000,"seconds":60}],"recent":[{"key":"steam:70","name":"Half","last":1766500000},{"name":"no key"},7],"hold":true,"holding":true})";
        QVERIFY(bus.registerObject(QStringLiteral("/Games"), &games, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_COMPARE(list("running").size(), 1);
        const QVariantMap game = list("running").at(0).toMap();
        QCOMPARE(game.value(QStringLiteral("name")).toString(), QStringLiteral("<b>Two Doors"));
        QCOMPARE(game.value(QStringLiteral("from")).toDouble(), 5e9); // more than an int holds
        QCOMPARE(list("recent").size(), 1);
        QCOMPARE(list("recent").at(0).toMap().value(QStringLiteral("last")).toDouble(), 1766500000000.0);
        QCOMPARE(link.state().value(QStringLiteral("hold")).toBool(), true);
        QCOMPARE(link.state().value(QStringLiteral("holding")).toBool(), true);

        const auto before = changed.size();
        games.say(games.state); // the same again
        QTRY_COMPARE(games.asked, 2);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);

        QSignalSpy refused(&link, &GamesLink::refused);
        link.start(QStringLiteral("steam:70"));
        link.hold(false);
        QTRY_COMPARE(games.log, QStringList({QStringLiteral("steam:70"), QStringLiteral("hold off")}));
        QTest::qWait(50);
        QCOMPARE(refused.size(), 0);
        games.answer = QStringLiteral("running"); // it is open already: no trouble
        link.start(QStringLiteral("steam:70"));
        games.answer = QStringLiteral("away");
        QTRY_COMPARE(games.log.size(), 3);
        link.start(QStringLiteral("steam:70"));
        QTRY_COMPARE(refused.size(), 1);
        QCOMPARE(refused.at(0).at(0).toString(), QStringLiteral("away"));

        FakeWindow window;
        QVERIFY(bus.registerObject(QStringLiteral("/Window"), &window, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name + QStringLiteral(".Window")));
        link.open(QStringLiteral("recent"));
        QTRY_COMPARE(window.log, QStringList(QStringLiteral("recent")));

        games.say("not JSON");
        QTRY_VERIFY(link.state().isEmpty());
        QByteArray many = R"({"recent":[)";
        for (int i = 0; i < 40; ++i)
            many += (i ? ",{\"key\":\"k\",\"name\":\"" : "{\"key\":\"k\",\"name\":\"") + QByteArray(5000, 'a') + "\"}";
        games.say(many + "]}");
        QTRY_COMPARE(list("recent").size(), 5);
        QCOMPARE(list("recent").at(0).toMap().value(QStringLiteral("name")).toString().size(), 200);
        bus.unregisterService(Name); // stopped or uninstalled: nothing is held any more
        QTRY_VERIFY(link.state().isEmpty());
    }

    void itsClockGoesOn()
    {
        const double before = GamesLink::clock();
        QTest::qWait(20);
        const double went = GamesLink::clock() - before;
        QVERIFY2(before > 0 && went >= 15, qPrintable(QString::number(went)));
    }
};

QTEST_GUILESS_MAIN(TestGamesLink)
#include "tst_gameslink.moc"
