#include "appsearch.h"
#include "calendarsource.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichContacts");
static QString s(const char *text) { return QString::fromUtf8(text); }

// Answers like Waldrich Contacts.
class FakeApp : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichContacts")

public:
    QString birthdays = s("[]"), people = s("[]");
    QStringList asked;
    qlonglong shown = 0;

    FakeApp()
    {
        QDBusConnection::sessionBus().registerObject(QStringLiteral("/Contacts"), this, QDBusConnection::ExportScriptableContents);
        QDBusConnection::sessionBus().registerService(Name);
    }
    ~FakeApp() override
    {
        QDBusConnection::sessionBus().unregisterService(Name);
        QDBusConnection::sessionBus().unregisterObject(QStringLiteral("/Contacts"));
    }
    void tell() { QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Contacts"), Name, QStringLiteral("Changed"))); }

public Q_SLOTS:
    Q_SCRIPTABLE QString Birthdays(const QString &from, const QString &to)
    {
        asked << from + QLatin1Char(' ') + to;
        return birthdays;
    }
    Q_SCRIPTABLE QString Search(const QString &words, int most) { return words == s("ana") && most > 0 ? people : s("[]"); }
    Q_SCRIPTABLE void Show(qlonglong id) { shown = id; }
};

class TestContactsLink : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;
    const QDate day = QDate::currentDate().addDays(1);
    QStringList titles(const CalendarSource &source) const
    {
        QStringList out;
        for (const auto &one : source.occurrences(day, day))
            out << one.toMap().value(s("title")).toString();
        return out;
    }

private Q_SLOTS:
    void initTestCase()
    {
        for (const char *name : {"XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"})
            qputenv(name, m_home.filePath(QString::fromLatin1(name)).toUtf8());
    }

    void withoutTheApp() // as it was before
    {
        ContactsLink link(nullptr, Name);
        CalendarSource source;
        source.setContacts(&link);
        QSignalSpy found(&link, &ContactsLink::found);
        link.find(s("ana"), 5);
        QTest::qWait(200);
        QVERIFY(!source.isConfigured() && titles(source).isEmpty() && found.isEmpty());
    }

    void birthdays()
    {
        FakeApp app;
        const QString on = day.toString(Qt::ISODate);
        app.birthdays = s("[{\"id\":1,\"name\":\"Ana Reis\",\"date\":\"%1\",\"age\":35},{\"id\":2,\"name\":\"Bo\",\"date\":\"%1\"},{\"id\":3,\"name\":\"X\",\"date\":\"soon\"},7]").arg(on);
        ContactsLink link(nullptr, Name);
        CalendarSource source;
        source.setContacts(&link);
        QTRY_COMPARE(titles(source), (QStringList{s("Ana Reis turns 35"), s("Birthday of Bo")}));
        QVERIFY(source.isConfigured() && source.isOk() && source.isLoaded());
        QCOMPARE(source.occurrences(day.addDays(1), day.addDays(3)).size(), 0);
        QCOMPARE(source.occurrences(day.addDays(-3), day.addDays(-1)).size(), 0);
        QVERIFY(source.upNext(5).at(0).toMap().value(s("allDay")).toBool());

        QCOMPARE(app.asked.size(), 1); // showing them asks nothing more, however far the month
        source.occurrences(day.addYears(5), day.addYears(5));
        QTest::qWait(300);
        QCOMPARE(app.asked.size(), 1);

        app.birthdays = s("[]"); // deleted there
        app.tell();
        QTRY_VERIFY(titles(source).isEmpty() && !source.isConfigured());
    }

    void onceWhenACalendarHasIt()
    {
        FakeApp app;
        app.birthdays = s("[{\"id\":1,\"name\":\"Ana Reis\",\"date\":\"%1\",\"age\":35},{\"id\":2,\"name\":\"Bo\",\"date\":\"%1\"}]").arg(day.toString(Qt::ISODate));
        QFile file(m_home.filePath(s("a.ics")));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:1\r\nSUMMARY:Birthday: ana reis\r\nDTSTART;VALUE=DATE:" + day.toString(s("yyyyMMdd")).toLatin1() + "\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n");
        file.close();
        ContactsLink link(nullptr, Name);
        CalendarSource source;
        source.setContacts(&link);
        source.setUrls({QUrl::fromLocalFile(file.fileName()).toString()});
        QTRY_COMPARE(titles(source), (QStringList{s("Birthday of Bo"), s("Birthday: ana reis")}));
    }

    void results()
    {
        const QVariantList all = ContactsLink::results(R"([{"id":7,"name":"Ana <b>Reis</b>","company":"Vão","phones":[{"value":"+55 11 5550","kind":"mobile"},{"value":"2"}],"emails":[{"value":"ana@example.org"}]},{"id":8,"name":"Bo","phones":[]},3])");
        QCOMPARE(all.size(), 3);
        const QVariantMap ana = all[0].toMap(), bo = all[1].toMap();
        QCOMPARE(ana[s("key")].toString(), s("waldrich-contacts:7"));
        QCOMPARE(ana[s("subtitle")].toString(), s("Vão · +55 11 5550 · ana@example.org"));
        QCOMPARE(ana[s("actions")].toList().size(), 2);
        QVERIFY(bo[s("actions")].toList().isEmpty());
        QVERIFY(ContactsLink::results("garbage").isEmpty());
    }

    void inTheSearch()
    {
        FakeApp app;
        app.people = s("[{\"id\":7,\"name\":\"Ana Reis\",\"phones\":[{\"value\":\"+55 11 5550\"}],\"emails\":[{\"value\":\"ana@example.org\"}]}]");
        ContactsLink link(nullptr, Name);
        AppSearch search;
        search.setContacts(&link);
        QSignalSpy copied(&search, &AppSearch::copyRequested);
        const auto key = [&search] {
            for (const auto &one : search.results())
                if (one.toMap().value(s("runner")).toString() == s("waldrich-contacts"))
                    return one.toMap().value(s("key")).toString();
            return QString();
        };
        search.prepare();
        search.setQuery(s("ana"));
        QTRY_COMPARE_WITH_TIMEOUT(key(), s("waldrich-contacts:7"), 10000);
        search.run(key(), 0);
        search.run(key(), 1);
        QCOMPARE(copied.size(), 2);
        QCOMPARE(copied[0][0].toString(), s("+55 11 5550"));
        QCOMPARE(copied[1][0].toString(), s("ana@example.org"));
        QCOMPARE(app.shown, 0);
        search.run(key());
        QTRY_COMPARE(app.shown, 7);
        search.setQuery(s("anab")); // nobody
        QTRY_VERIFY_WITH_TIMEOUT(!search.querying() && key().isEmpty(), 10000);
        search.clear();
        QVERIFY(search.results().isEmpty());
    }
};

QTEST_MAIN(TestContactsLink)
#include "tst_contactslink.moc"
