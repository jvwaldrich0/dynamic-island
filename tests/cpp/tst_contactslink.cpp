#include "calendarsource.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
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
    QString birthdays = s("[]");
    QStringList asked;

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
        QTest::qWait(200);
        QVERIFY(!source.isConfigured() && titles(source).isEmpty());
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
};

QTEST_MAIN(TestContactsLink)
#include "tst_contactslink.moc"
