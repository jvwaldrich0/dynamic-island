#include "calendarsource.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QJsonDocument>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTest>

static const QString Name = QStringLiteral("test.WaldrichCalendar");
static QString s(const char *text) { return QString::fromUtf8(text); }

// Answers like Waldrich Calendar.
class FakeApp : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.WaldrichCalendar")

public:
    QJsonArray events, accounts, calendars;
    QList<QPair<QDate, QDate>> asked;

    FakeApp()
    {
        QDBusConnection::sessionBus().registerObject(QStringLiteral("/Calendar"), this, QDBusConnection::ExportScriptableContents);
        QDBusConnection::sessionBus().registerService(Name);
    }
    ~FakeApp() override
    {
        QDBusConnection::sessionBus().unregisterService(Name);
        QDBusConnection::sessionBus().unregisterObject(QStringLiteral("/Calendar"));
    }
    void add(const QString &title, const QDateTime &start, const QString &calendar, const QJsonObject &more = {})
    {
        QJsonObject one{{s("title"), title}, {s("calendar"), calendar}, {s("allDay"), false}, {s("at"), double(start.toMSecsSinceEpoch())}, {s("until"), double(start.addSecs(3600).toMSecsSinceEpoch())}};
        for (auto it = more.begin(); it != more.end(); ++it)
            one.insert(it.key(), it.value());
        events.append(one);
    }
    void account(const QString &kind, const QString &state, const QString &mark = {}, double last = 1)
    {
        accounts = {QJsonObject{{s("id"), s("acc")}, {s("kind"), kind}, {s("state"), state}, {s("mark"), mark}, {s("last"), last}}};
    }
    void tell() { QDBusConnection::sessionBus().send(QDBusMessage::createSignal(QStringLiteral("/Calendar"), Name, QStringLiteral("Changed"))); }

public Q_SLOTS:
    Q_SCRIPTABLE QString State() { return QString::fromUtf8(QJsonDocument(QJsonObject{{s("accounts"), accounts}, {s("calendars"), calendars}}).toJson()); }
    Q_SCRIPTABLE QString Events(const QString &from, const QString &to)
    {
        asked.append({QDate::fromString(from, Qt::ISODate), QDate::fromString(to, Qt::ISODate)});
        return QString::fromUtf8(QJsonDocument(QJsonObject{{s("events"), events}}).toJson());
    }
};

// One address with a calendar, and a made-up Google.
class Web : public QTcpServer
{
public:
    QByteArray ics;
    QByteArray items = "[]";
    QStringList asked;
    Web()
    {
        listen(QHostAddress::LocalHost);
        connect(this, &QTcpServer::newConnection, this, [this] {
            auto *socket = nextPendingConnection();
            connect(socket, &QTcpSocket::readyRead, this, [this, socket] {
                const QString path = QUrl(QString::fromLatin1(socket->readAll().split(' ').value(1))).path();
                asked << path;
                const QByteArray body = path == s("/token") ? QByteArray("{\"access_token\":\"a\",\"expires_in\":3600}") : path.startsWith(s("/calendars/")) ? "{\"items\":" + items + "}" : ics;
                socket->write("HTTP/1.1 200 X\r\nConnection: close\r\nContent-Length: " + QByteArray::number(body.size()) + "\r\n\r\n" + body);
                socket->disconnectFromHost();
            });
        });
    }
    QString base() const { return s("http://127.0.0.1:%1").arg(serverPort()); }
};

class TestAccount : public GoogleAccount
{
protected:
    void readStore(const std::function<void(const QByteArray &, const QString &)> &done) override { done("{\"id\":\"app\",\"secret\":\"s\",\"refresh\":\"lasting\",\"email\":\"me@example.com\"}", {}); }
    void writeStore(const QByteArray &, const std::function<void(const QString &)> &done) override { done({}); }
    void clearStore() override { }
};

class TestCalendarLink : public QObject
{
    Q_OBJECT

    // Tomorrow, so it doesn't end while the tests run.
    const QDate day = QDate::currentDate().addDays(1);
    QDateTime at(int hour) const { return QDateTime(day, QTime(hour, 0)); }
    QByteArray ics(const QString &title, int hour) const
    {
        return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:" + title.toUtf8() + "\r\nSUMMARY:" + title.toUtf8() + "\r\nDTSTART:" + at(hour).toUTC().toString(s("yyyyMMdd'T'HHmmss'Z'")).toLatin1() + "\r\nDTEND:" + at(hour + 1).toUTC().toString(s("yyyyMMdd'T'HHmmss'Z'")).toLatin1()
            + "\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
    }
    QStringList titles(const CalendarSource &source) const
    {
        QStringList out;
        for (const auto &one : source.occurrences(day, day))
            out << one.toMap().value(s("title")).toString();
        return out;
    }

private Q_SLOTS:
    void withoutTheApp() // as it was before
    {
        Web web;
        web.ics = ics(s("Mine"), 9);
        CalendarLink link(nullptr, Name);
        CalendarSource source;
        QVERIFY(!source.isConfigured());
        source.setLink(&link);
        QVERIFY(!source.isConfigured());
        source.setUrls({web.base() + s("/a.ics")});
        QTRY_COMPARE(titles(source), QStringList{s("Mine")});
        // installed and still empty: nothing is lost
        {
            FakeApp app;
            QTRY_VERIFY(link.linked());
            QCOMPARE(titles(source), QStringList{s("Mine")});
            QCOMPARE(web.asked.size(), 1);
        }
        QTRY_VERIFY(!link.linked());
        QCOMPARE(titles(source), QStringList{s("Mine")});
    }

    void bothTogether()
    {
        Web web;
        web.ics = ics(s("Mine"), 9);
        FakeApp app;
        app.add(s("Early"), at(8), s("local"), {{s("reminds"), true}, {s("link"), s("https://meet.google.com/x")}});
        app.add(s("Mine"), at(9), s("local")); // the same from elsewhere
        app.add(s("Mine"), at(15), s("local"));
        app.add(s("Off"), at(16), s("local"), {{s("cancelled"), true}});
        app.events.append(QJsonObject{{s("title"), s("Trip")}, {s("calendar"), s("local")}, {s("allDay"), true}, {s("start"), day.toString(Qt::ISODate)}, {s("end"), day.addDays(2).toString(Qt::ISODate)}});
        CalendarLink link(nullptr, Name);
        CalendarSource source;
        source.setLink(&link);
        source.setUrls({web.base() + s("/a.ics")});
        QTRY_COMPARE(titles(source), QStringList({s("Trip"), s("Early"), s("Mine"), s("Mine")}));
        QCOMPARE(source.occurrences(day.addDays(2), day.addDays(2)).size(), 1);
        QCOMPARE(source.occurrences(day.addDays(3), day.addDays(3)).size(), 0);
        const auto next = source.upNext(2);
        QCOMPARE(next.size(), 2);
        QCOMPARE(next[1].toMap().value(s("title")).toString(), s("Early"));
        QCOMPARE(next[1].toMap().value(s("reminds")).toBool(), true);
        QCOMPARE(next[1].toMap().value(s("link")).toString(), s("https://meet.google.com/x"));
        // something changes there
        app.events.removeFirst();
        app.tell();
        QTRY_COMPARE(titles(source), QStringList({s("Trip"), s("Mine"), s("Mine")}));
        // a month far away is asked for once
        const auto before = app.asked.size();
        for (int i = 0; i < 5; ++i)
            source.occurrences(day.addYears(1), day.addYears(1));
        QTRY_COMPARE(app.asked.size(), before + 1);
        QVERIFY(app.asked.last().second >= day.addYears(1));
        QTest::qWait(200);
        source.occurrences(day.addYears(1), day.addYears(1));
        QTest::qWait(200);
        QCOMPARE(app.asked.size(), before + 1);
    }

    void sameAddress()
    {
        Web web;
        web.ics = ics(s("Theirs"), 9);
        const QString url = web.base() + s("/a.ics");
        FakeApp app;
        app.account(s("ics"), s("fine"), QString::fromLatin1(QCryptographicHash::hash(url.toUtf8(), QCryptographicHash::Sha256).toHex()));
        app.calendars = {QJsonObject{{s("id"), s("feed")}, {s("account"), s("acc")}}};
        app.add(s("Theirs"), at(9), s("feed"));
        CalendarLink link(nullptr, Name);
        QTRY_VERIFY(link.linked());
        CalendarSource source;
        source.setLink(&link);
        source.setUrls({url});
        QCOMPARE(titles(source), QStringList{s("Theirs")});
        QTest::qWait(100);
        QCOMPARE(web.asked.size(), 0); // not downloaded twice
        QVERIFY(source.isLoaded() && source.isOk() && source.isConfigured());
        // its copy stops, and the event moves: only the new one
        web.ics = ics(s("Theirs"), 11);
        app.account(s("ics"), s("error"), app.accounts[0][s("mark")].toString());
        app.tell();
        QTRY_COMPARE(web.asked.size(), 1);
        QTRY_COMPARE(source.occurrences(day, day).value(0).toMap().value(s("start")).toDateTime(), at(11));
        QCOMPARE(titles(source), QStringList{s("Theirs")});
    }

    void sameGoogle()
    {
        Web web;
        web.items = "[{\"id\":\"1\",\"summary\":\"Standup\",\"start\":{\"dateTime\":\"" + at(9).toOffsetFromUtc(0).toString(Qt::ISODate).toLatin1() + "\"},\"end\":{\"dateTime\":\"" + at(10).toOffsetFromUtc(0).toString(Qt::ISODate).toLatin1() + "\"}}]";
        TestAccount account;
        account.setServer(web.base());
        account.setEnabled(true);
        QVERIFY(account.isSignedIn());
        CalendarLink link(nullptr, Name);
        CalendarSource source;
        source.setLink(&link);
        source.setAccount(&account);
        QTRY_COMPARE(titles(source), QStringList{s("Standup")}); // without the app

        FakeApp app;
        app.calendars = {QJsonObject{{s("id"), s("main")}, {s("account"), s("acc")}, {s("google"), s("me@example.com")}}, QJsonObject{{s("id"), s("team")}, {s("account"), s("acc")}, {s("google"), s("team@group.calendar.google.com")}}};
        app.account(s("google"), s("syncing"), {}, 0); // signing in, nothing there yet
        app.tell();
        QTRY_VERIFY(link.linked());
        QCOMPARE(titles(source), QStringList{s("Standup")});

        app.add(s("Standup"), at(9), s("main"), {{s("reminds"), true}});
        app.add(s("Team"), at(12), s("team"));
        app.account(s("google"), s("fine"));
        app.tell();
        QTRY_COMPARE(titles(source), QStringList({s("Standup"), s("Team")}));
        const auto asked = web.asked.size();
        source.refresh();
        QTest::qWait(100);
        QCOMPARE(web.asked.size(), asked); // from the app only
        QVERIFY(source.occurrences(day, day)[0].toMap().value(s("reminds")).toBool());

        // the sign-in of the app ends: the island's own goes on, and what moved is there once
        web.items.replace("Standup", "Standup, later");
        app.account(s("google"), s("password"));
        app.tell();
        QTRY_COMPARE(titles(source), QStringList({s("Standup, later"), s("Team")}));
        // another account there: both
        app.calendars = {QJsonObject{{s("id"), s("main")}, {s("account"), s("acc")}, {s("google"), s("other@example.com")}}};
        app.account(s("google"), s("fine"));
        app.tell();
        QTRY_COMPARE(titles(source), QStringList({s("Standup"), s("Standup, later"), s("Team")}).mid(0, 3));
    }

    void addressesOfGoogle()
    {
        QCOMPARE(CalendarLink::googleId(s("https://calendar.google.com/calendar/ical/me%40example.com/private-0/basic.ics")), s("me@example.com"));
        QCOMPARE(CalendarLink::googleId(s("https://www.google.com/calendar/ical/a%23b%40group.v.calendar.google.com/public/basic.ics")), s("a#b@group.v.calendar.google.com"));
        QCOMPARE(CalendarLink::googleId(s("https://example.com/calendar/ical/me%40example.com/basic.ics")), QString());
        FakeApp app;
        app.calendars = {QJsonObject{{s("id"), s("main")}, {s("account"), s("acc")}, {s("google"), s("me@example.com")}}};
        app.account(s("google"), s("offline"));
        CalendarLink link(nullptr, Name);
        QTRY_VERIFY(link.linked());
        QVERIFY(link.coversUrl(s("https://calendar.google.com/calendar/ical/me%40example.com/private-0/basic.ics")));
        QVERIFY(!link.coversUrl(s("https://calendar.google.com/calendar/ical/you%40example.com/private-0/basic.ics")));
        QVERIFY(!link.coversUrl(s("https://example.com/a.ics")));
    }
};

QTEST_GUILESS_MAIN(TestCalendarLink)
#include "tst_calendarlink.moc"
