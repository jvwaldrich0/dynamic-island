#include "storelink.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichStore");

// Answers like the service of Waldrich Store.
class FakeStore : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichStore")

public:
    QByteArray state = "{}";
    QStringList log;
    int asked = 0;
    void say(const QByteArray &next)
    {
        state = next;
        QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Store"), Name, QStringLiteral("Changed")));
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString State()
    {
        ++asked;
        return QString::fromUtf8(state);
    }
    Q_SCRIPTABLE void Open(const QString &page) { log << page; }
    Q_SCRIPTABLE void Check(bool all) { log << (all ? QStringLiteral("all") : QStringLiteral("look")); }
};

class TestStoreLink : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void tellsWhatWaits()
    {
        auto bus = QDBusConnection::sessionBus();
        StoreLink link(nullptr, Name);
        QSignalSpy changed(&link, &StoreLink::changed);
        const auto at = [&](const char *name) { return link.state().value(QLatin1String(name)); };
        QTest::qWait(50);
        QVERIFY(link.state().isEmpty());
        FakeStore store;
        store.state = R"({"count":3,"packages":2,"apps":1,"firmware":0,"restart":["linux"],"percent":-1,"title":"","job":{}})";
        QVERIFY(bus.registerObject(QStringLiteral("/Store"), &store, QDBusConnection::ExportScriptableContents));
        QVERIFY(bus.registerService(Name));
        QTRY_COMPARE(at("count").toInt(), 3);
        QCOMPARE(at("packages").toInt(), 2);
        QCOMPARE(at("restart").toBool(), true);
        QCOMPARE(at("active").toBool(), false);

        store.say(R"({"count":3,"packages":2,"apps":1,"percent":40,"title":"The system","job":{"active":true,"asking":false}})");
        QTRY_COMPARE(at("active").toBool(), true);
        QCOMPARE(at("percent").toInt(), 40);
        QCOMPARE(at("title").toString(), QStringLiteral("The system"));
        QCOMPARE(at("restart").toBool(), false);
        const auto before = changed.size();
        store.say(store.state); // the same again
        QTRY_COMPARE(store.asked, 3);
        QTest::qWait(50);
        QCOMPARE(changed.size(), before);

        link.look();
        link.open(QStringLiteral("updates"));
        QTRY_COMPARE(store.log, QStringList({QStringLiteral("look"), QStringLiteral("updates")}));
        store.say("not JSON");
        QTRY_VERIFY(link.state().isEmpty());

        store.say(R"({"count":1})");
        QTRY_COMPARE(at("count").toInt(), 1);
        QCOMPARE(at("percent").toInt(), -1);
        bus.unregisterService(Name); // uninstalled: nothing of it is left
        QTRY_VERIFY(link.state().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestStoreLink)
#include "tst_storelink.moc"
