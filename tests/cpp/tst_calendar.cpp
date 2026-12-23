#include "calendarsource.h"

#include <QCryptographicHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSignalSpy>
#include <QTcpServer>
#include <QThread>
#include <QtConcurrent/QtConcurrentRun>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>
#include <QUrlQuery>

namespace
{
QByteArray ics(const QByteArray &events)
{
    return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//test//EN\r\n" + events + "END:VCALENDAR\r\n";
}

const QDateTime kFrom(QDate(2026, 10, 1), QTime(0, 0), QTimeZone::UTC);
const QDateTime kTo(QDate(2026, 11, 1), QTime(0, 0), QTimeZone::UTC);

const QByteArray kSingle =
    "BEGIN:VEVENT\r\nUID:single@test\r\nDTSTART:20261023T080000Z\r\nDTEND:20261023T084500Z\r\nSUMMARY:Design review\r\nEND:VEVENT\r\n";
const QByteArray kAllDay =
    "BEGIN:VEVENT\r\nUID:allday@test\r\nDTSTART;VALUE=DATE:20261024\r\nDTEND;VALUE=DATE:20261025\r\nSUMMARY:Holiday\r\nEND:VEVENT\r\n";

// A made-up Google: answers by path, and keeps what it was asked.
class FakeGoogle : public QTcpServer
{
public:
    QHash<QString, QPair<int, QByteArray>> answers;
    QStringList asked;
    QHash<QString, QByteArray> bodies;
    QByteArray authorization;

    FakeGoogle()
    {
        listen(QHostAddress::LocalHost);
        connect(this, &QTcpServer::newConnection, this, [this] {
            auto *socket = nextPendingConnection();
            connect(socket, &QTcpSocket::readyRead, this, [this, socket, got = QByteArray()]() mutable {
                got += socket->readAll();
                const int head = got.indexOf("\r\n\r\n");
                if (head < 0)
                    return;
                static const QRegularExpression size(QStringLiteral("content-length: (\\d+)"), QRegularExpression::CaseInsensitiveOption);
                if (got.size() < head + 4 + size.match(QString::fromLatin1(got.left(head))).captured(1).toInt())
                    return;
                static const QRegularExpression bearer(QStringLiteral("authorization: (.+)\r"), QRegularExpression::CaseInsensitiveOption);
                const QString target = QString::fromLatin1(got.split(' ').value(1));
                const QString path = QUrl(target).path();
                asked << target;
                bodies[path] = got.mid(head + 4);
                if (const auto m = bearer.match(QString::fromLatin1(got.left(head + 2))); m.hasMatch())
                    authorization = m.captured(1).toLatin1();
                const bool second = target.contains(QStringLiteral("pageToken"));
                const auto [status, body] = answers.value(second ? path + QStringLiteral("#2") : path, {404, "{}"});
                socket->write("HTTP/1.1 " + QByteArray::number(status) + " X\r\nConnection: close\r\nContent-Length: " + QByteArray::number(body.size()) + "\r\n\r\n" + body);
                socket->disconnectFromHost();
            });
        });
        answers[QStringLiteral("/token")] = {200, R"({"access_token":"access","expires_in":3600,"refresh_token":"lasting"})"};
        answers[QStringLiteral("/calendars/primary")] = {200, R"({"id":"me@example.com"})"};
        answers[QStringLiteral("/calendars/primary/events")] = {200, R"({"items":[]})"};
    }
    QString base() const { return QStringLiteral("http://127.0.0.1:%1").arg(serverPort()); }
};

class TestAccount : public GoogleAccount
{
public:
    QByteArray store;
    int reads = 0;

protected:
    void readStore(const std::function<void(const QByteArray &, const QString &)> &done) override { ++reads; done(store, {}); }
    void writeStore(const QByteArray &data, const std::function<void(const QString &)> &done) override { store = data; done({}); }
    void clearStore() override { store.clear(); }
};

const QByteArray kStored = R"({"id":"app","secret":"s","refresh":"lasting","email":"me@example.com"})";

// JSON with single quotes: moc loses its way in raw strings inside the test class.
QByteArray json(const char *text)
{
    return QByteArray(text).replace('\'', '"');
}

QUrlQuery form(const QByteArray &body)
{
    return QUrlQuery(QString::fromLatin1(body));
}
}

class TestCalendar : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testSingleEvent()
    {
        const auto occ = CalendarSource::expand({ics(kSingle)}, kFrom, kTo);
        QCOMPARE(occ.size(), 1);
        QCOMPARE(occ[0].title, QStringLiteral("Design review"));
        QCOMPARE(occ[0].start.toUTC(), QDateTime(QDate(2026, 10, 23), QTime(8, 0), QTimeZone::UTC));
        QCOMPARE(occ[0].end.toUTC(), QDateTime(QDate(2026, 10, 23), QTime(8, 45), QTimeZone::UTC));
        QCOMPARE(occ[0].allDay, false);
    }

    void testNoteIsTheDescriptionsFirstLine()
    {
        const QByteArray holiday =
            "BEGIN:VEVENT\r\nUID:diwali@test\r\nDTSTART;VALUE=DATE:20261108\r\nDTEND;VALUE=DATE:20261109\r\nSUMMARY:Diwali/Deepavali\r\n"
            "DESCRIPTION:Public holiday\\nTo hide observances, go to Google Calendar Settings\r\nEND:VEVENT\r\n";
        const auto occ = CalendarSource::expand({ics(holiday)}, QDateTime(QDate(2026, 11, 1), QTime(0, 0)), QDateTime(QDate(2026, 11, 30), QTime(0, 0)));
        QCOMPARE(occ.size(), 1);
        QCOMPARE(occ.first().title, QStringLiteral("Diwali/Deepavali"));
        QCOMPARE(occ.first().note, QStringLiteral("Public holiday"));
        QVERIFY(occ.first().allDay);
    }

    void testDayShowsOnlyThatDay()
    {
        // Around Fri 23 Oct: an all-day event the day before and the day after, one at midnight
        // after, and one during the day.
        const QByteArray events =
            "BEGIN:VEVENT\r\nUID:before@test\r\nDTSTART;VALUE=DATE:20261022\r\nDTEND;VALUE=DATE:20261023\r\nSUMMARY:Thursday holiday\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:after@test\r\nDTSTART;VALUE=DATE:20261024\r\nDTEND;VALUE=DATE:20261025\r\nSUMMARY:Saturday holiday\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:midnight@test\r\nDTSTART:20261024T000000\r\nDTEND:20261024T010000\r\nSUMMARY:Midnight party\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:during@test\r\nDTSTART:20261023T150000\r\nDTEND:20261023T160000\r\nSUMMARY:Friday meeting\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:span@test\r\nDTSTART;VALUE=DATE:20261022\r\nDTEND;VALUE=DATE:20261025\r\nSUMMARY:Three-day festival\r\nEND:VEVENT\r\n";
        const auto parsed = QList<CalendarSource::Parsed>{CalendarSource::parse(ics(events))};
        const auto raw = CalendarSource::expand(parsed, QDate(2026, 10, 23).startOfDay(), QDate(2026, 10, 24).startOfDay());
        // The expansion alone also returns neighbours that touch the day's edges.
        QVERIFY(raw.size() > 2);
        const auto day = CalendarSource::forDays(raw, QDate(2026, 10, 23), QDate(2026, 10, 23));
        QStringList titles;
        for (const auto &o : day)
            titles << o.title;
        titles.sort();
        QCOMPARE(titles, QStringList({QStringLiteral("Friday meeting"), QStringLiteral("Three-day festival")}));
    }

    void testMeetingLink()
    {
        const QByteArray meet =
            "BEGIN:VEVENT\r\nUID:meet@test\r\nDTSTART:20261023T070000Z\r\nDTEND:20261023T084500Z\r\nSUMMARY:Sync\r\n"
            "DESCRIPTION:Agenda first.\\nJoin: https://meet.google.com/abc-defg-hij?authuser=0 thanks\r\nEND:VEVENT\r\n";
        const auto occ = CalendarSource::expand({ics(meet + kSingle)}, kFrom, kTo);
        QCOMPARE(occ[0].link, QStringLiteral("https://meet.google.com/abc-defg-hij?authuser=0"));
        QCOMPARE(occ[1].link, QString());
        QCOMPARE(CalendarSource::meetingLink(QStringLiteral("Room 4, https://us02web.zoom.us/j/123456?pwd=x")), QStringLiteral("https://us02web.zoom.us/j/123456?pwd=x"));
        QCOMPARE(CalendarSource::meetingLink(QStringLiteral("<https://teams.microsoft.com/l/meetup-join/19%3a>")), QStringLiteral("https://teams.microsoft.com/l/meetup-join/19%3a"));
        QCOMPARE(CalendarSource::meetingLink(QStringLiteral("https://example.com/meet")), QString());
    }

    void testAllDay()
    {
        const auto occ = CalendarSource::expand({ics(kAllDay)}, kFrom, kTo);
        QCOMPARE(occ.size(), 1);
        QCOMPARE(occ[0].allDay, true);
        QCOMPARE(occ[0].start.date(), QDate(2026, 10, 24));
    }

    void testWeeklyRecurring()
    {
        const QByteArray weekly =
            "BEGIN:VEVENT\r\nUID:gym@test\r\nDTSTART:20261005T100000Z\r\nDTEND:20261005T104500Z\r\n"
            "RRULE:FREQ=WEEKLY;COUNT=3\r\nSUMMARY:Gym\r\nEND:VEVENT\r\n";
        const auto occ = CalendarSource::expand({ics(weekly)}, kFrom, kTo);
        QCOMPARE(occ.size(), 3);
        QCOMPARE(occ[2].start.toUTC().date(), QDate(2026, 10, 19));
    }

    void testRecurringWithException()
    {
        const QByteArray events =
            "BEGIN:VEVENT\r\nUID:standup@test\r\nDTSTART:20261005T090000Z\r\nDTEND:20261005T091500Z\r\n"
            "RRULE:FREQ=WEEKLY;COUNT=4\r\nEXDATE:20261012T090000Z\r\nSUMMARY:Standup\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:standup@test\r\nRECURRENCE-ID:20261019T090000Z\r\n"
            "DTSTART:20261020T100000Z\r\nDTEND:20261020T101500Z\r\nSUMMARY:Standup (moved)\r\nEND:VEVENT\r\n";
        const auto occ = CalendarSource::expand({ics(events)}, kFrom, kTo);
        QStringList starts;
        for (const auto &o : occ)
            starts << o.start.toUTC().toString(Qt::ISODate);
        QCOMPARE(starts,
                 QStringList({QStringLiteral("2026-10-05T09:00:00Z"), QStringLiteral("2026-10-20T10:00:00Z"), QStringLiteral("2026-10-26T09:00:00Z")}));
        QCOMPARE(occ[1].title, QStringLiteral("Standup (moved)"));
    }

    void testMergeTwoDocs()
    {
        const auto occ = CalendarSource::expand({ics(kSingle), ics(kAllDay)}, kFrom, kTo);
        QCOMPARE(occ.size(), 2);
        QVERIFY(occ[0].start <= occ[1].start);
    }

    void testCancelledSkipped()
    {
        const QByteArray events =
            "BEGIN:VEVENT\r\nUID:sync@test\r\nDTSTART:20261005T090000Z\r\nDTEND:20261005T091500Z\r\n"
            "RRULE:FREQ=WEEKLY;COUNT=2\r\nSUMMARY:1:1\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:sync@test\r\nRECURRENCE-ID:20261012T090000Z\r\nSTATUS:CANCELLED\r\n"
            "DTSTART:20261012T090000Z\r\nDTEND:20261012T091500Z\r\nSUMMARY:1:1\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:gone@test\r\nSTATUS:CANCELLED\r\nDTSTART:20261015T090000Z\r\n"
            "DTEND:20261015T100000Z\r\nSUMMARY:Gone\r\nEND:VEVENT\r\n";
        const auto occ = CalendarSource::expand({ics(events)}, kFrom, kTo);
        QCOMPARE(occ.size(), 1);
        QCOMPARE(occ[0].start.toUTC().date(), QDate(2026, 10, 5));
    }

    void testUpcomingIncludesAllDayToday()
    {
        const QDateTime now(QDate(2026, 10, 24), QTime(15, 0));
        const auto occ = CalendarSource::upcoming({ics(kAllDay + kSingle)}, now, 5);
        QCOMPARE(occ.size(), 1);
        QCOMPARE(occ[0].title, QStringLiteral("Holiday"));
    }

    void testUpcomingDropsEnded()
    {
        const QDateTime now(QDate(2026, 10, 23), QDateTime::fromString(QStringLiteral("2026-10-23T09:00:00Z"), Qt::ISODate).toLocalTime().time());
        const auto occ = CalendarSource::upcoming({ics(kSingle)}, QDateTime::fromString(QStringLiteral("2026-10-23T09:00:00Z"), Qt::ISODate), 5);
        QCOMPARE(occ.size(), 0);
        Q_UNUSED(now);
    }

    void testStuckDownloadTimesOut()
    {
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        QList<QTcpSocket *> held;
        connect(&server, &QTcpServer::newConnection, this, [&] { held << server.nextPendingConnection(); });

        CalendarSource source;
        source.setTransferTimeout(300);
        QSignalSpy spy(&source, &CalendarSource::changed);
        source.setUrls({QStringLiteral("http://127.0.0.1:%1/cal.ics").arg(server.serverPort())});
        QVERIFY(spy.wait(3000));
        while (source.isLoaded() == false && spy.wait(3000)) { }
        QCOMPARE(source.isLoaded(), true);
        QCOMPARE(source.isOk(), false);
    }

    void testLoadedAndStaleRetry()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("cal.ics"));
        CalendarSource source;
        QCOMPARE(source.isLoaded(), false);
        QSignalSpy spy(&source, &CalendarSource::changed);
        source.setUrls({QUrl::fromLocalFile(path).toString()});
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), false);

        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(ics(kSingle));
        file.close();
        // A failed round counts as stale, so opening the panel retries right away.
        source.refreshIfStale();
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), true);
    }

    void testFetchFailureKeepsEvents()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("cal.ics"));
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(ics(kSingle));
        file.close();

        CalendarSource source;
        QSignalSpy spy(&source, &CalendarSource::changed);
        source.setUrls({QUrl::fromLocalFile(path).toString()});
        source.refresh();
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), true);
        QCOMPARE(source.occurrences(QDate(2026, 10, 1), QDate(2026, 10, 31)).size(), 1);

        QFile::remove(path);
        source.refresh();
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), false);
        QCOMPARE(source.occurrences(QDate(2026, 10, 1), QDate(2026, 10, 31)).size(), 1);
    }

    void testNotICalFailsAndKeepsEvents()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("cal.ics"));
        auto write = [&](const QByteArray &data) {
            QFile file(path);
            QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
            file.write(data);
        };
        write(ics(kSingle));
        CalendarSource source;
        QSignalSpy spy(&source, &CalendarSource::changed);
        source.setUrls({QUrl::fromLocalFile(path).toString()});
        source.refresh();
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), true);
        // A sign-in page where the calendar should be.
        write("<html><body>Sign in</body></html>");
        source.refresh();
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), false);
        QCOMPARE(source.occurrences(QDate(2026, 10, 1), QDate(2026, 10, 31)).size(), 1);
        // The same page again is still a failure, not an unchanged download.
        source.refresh();
        QVERIFY(spy.wait(3000));
        QCOMPARE(source.isOk(), false);
    }

    void testParsedCalendarBelongsToTheMainThread()
    {
        // Polled: waiting on the future would run the parse here instead of on a pool thread.
        auto future = QtConcurrent::run([] {
            return std::pair(CalendarSource::parse(ics(kSingle)), QThread::currentThread());
        });
        QTRY_VERIFY(future.isFinished());
        const auto [calendar, ranOn] = future.result();
        QVERIFY(ranOn != QThread::currentThread());
        QVERIFY(calendar);
        QCOMPARE(calendar->thread(), QThread::currentThread());
    }

    void testGoogleEvents()
    {
        const auto events = QJsonDocument::fromJson(json("["
            "{'id':'a','status':'confirmed','summary':'Daily','start':{'dateTime':'2026-10-23T09:00:00-03:00'},'end':{'dateTime':'2026-10-23T09:15:00-03:00'},'hangoutLink':'https://meet.google.com/abc'},"
            "{'id':'b','summary':'Trip','start':{'date':'2026-10-24'},'end':{'date':'2026-10-26'}},"
            "{'id':'c','summary':'Home','eventType':'workingLocation','start':{'date':'2026-10-23'},'end':{'date':'2026-10-24'}},"
            "{'id':'d','summary':'Gone','status':'cancelled','start':{'date':'2026-10-23'},'end':{'date':'2026-10-24'}},"
            "{'id':'e','summary':'Broken'},"
            "{'id':'f','summary':'Zoom','start':{'dateTime':'2026-10-27T12:00:00Z'},'end':{'dateTime':'2026-10-27T13:00:00Z'},"
            "'conferenceData':{'entryPoints':[{'entryPointType':'phone','uri':'tel:1'},{'entryPointType':'video','uri':'https://x.zoom.us/j/1'}]}}"
            "]")).array();
        const auto occ = CalendarSource::expand(QList{CalendarSource::fromGoogle(events)}, kFrom, kTo);
        QCOMPARE(occ.size(), 3);
        QCOMPARE(occ[0].title, QStringLiteral("Daily"));
        QCOMPARE(occ[0].start.toUTC(), QDateTime(QDate(2026, 10, 23), QTime(12, 0), QTimeZone::UTC));
        QCOMPARE(occ[0].link, QStringLiteral("https://meet.google.com/abc"));
        QVERIFY(occ[1].allDay);
        // On the 24th and the 25th, not the 26th.
        QCOMPARE(CalendarSource::forDays(occ, QDate(2026, 10, 25), QDate(2026, 10, 25)).size(), 1);
        QCOMPARE(CalendarSource::forDays(occ, QDate(2026, 10, 26), QDate(2026, 10, 26)).size(), 0);
        QCOMPARE(occ[2].link, QStringLiteral("https://x.zoom.us/j/1"));
    }

    void testGoogleSignIn()
    {
        FakeGoogle google;
        TestAccount account;
        account.setServer(google.base());
        QTemporaryDir dir;
        auto client = [&](const QByteArray &data) {
            QFile file(dir.filePath(QStringLiteral("client.json")));
            [&] { QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate)); }();
            file.write(data);
            return QUrl::fromLocalFile(file.fileName());
        };
        QSignalSpy browser(&account, &GoogleAccount::browserRequested);
        account.signIn(client(json("{'web':{'client_id':'app','client_secret':'s'}}")));
        QVERIFY(!account.error().isEmpty());
        QCOMPARE(browser.size(), 0);

        account.signIn(client(json("{'installed':{'client_id':'app','client_secret':'s'}}")));
        QCOMPARE(browser.size(), 1);
        QVERIFY(account.isBusy());
        const QUrlQuery asked(browser[0][0].toUrl());
        QCOMPARE(asked.queryItemValue(QStringLiteral("scope"), QUrl::FullyDecoded), QStringLiteral("https://www.googleapis.com/auth/calendar.readonly"));
        const QString redirect = asked.queryItemValue(QStringLiteral("redirect_uri"), QUrl::FullyDecoded);

        QNetworkAccessManager net;
        auto visit = [&](const QString &query) {
            auto *reply = net.get(QNetworkRequest(QUrl(redirect + QStringLiteral("/?") + query)));
            QSignalSpy done(reply, &QNetworkReply::finished);
            done.wait(3000);
            return reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        };
        // Another page trying to slip in a code of its own.
        QCOMPARE(visit(QStringLiteral("code=evil&state=guess")), 404);
        QVERIFY(account.isBusy());
        QVERIFY(google.asked.isEmpty());

        QCOMPARE(visit(QStringLiteral("code=4%2Fabc&state=") + asked.queryItemValue(QStringLiteral("state"))), 200);
        QTRY_VERIFY(account.isSignedIn());
        QCOMPARE(account.email(), QStringLiteral("me@example.com"));
        QCOMPARE(google.authorization, QByteArray("Bearer access"));
        const QUrlQuery sent = form(google.bodies[QStringLiteral("/token")]);
        QCOMPARE(sent.queryItemValue(QStringLiteral("code"), QUrl::FullyDecoded), QStringLiteral("4/abc"));
        const QByteArray verifier = sent.queryItemValue(QStringLiteral("code_verifier")).toLatin1();
        QCOMPARE(QCryptographicHash::hash(verifier, QCryptographicHash::Sha256).toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals),
                 asked.queryItemValue(QStringLiteral("code_challenge")).toLatin1());
        QCOMPARE(QJsonDocument::fromJson(account.store).object(), QJsonDocument::fromJson(kStored).object());

        account.signOut();
        QVERIFY(!account.isSignedIn() && !account.hasClient());
        QVERIFY(account.store.isEmpty());
        QTRY_COMPARE(google.bodies[QStringLiteral("/revoke")], QByteArray("token=lasting"));
    }

    void testGoogleSignInRefused()
    {
        FakeGoogle google;
        google.answers[QStringLiteral("/calendars/primary")] = {403, json("{'error':{'message':'The API is disabled'}}")};
        TestAccount account;
        account.setServer(google.base());
        account.store = json("{'id':'app','secret':'s','refresh':'','email':''}");
        QCOMPARE(account.reads, 0);
        account.setEnabled(true);
        QVERIFY(account.needsSignIn());
        QSignalSpy browser(&account, &GoogleAccount::browserRequested);
        QNetworkAccessManager net;
        auto answer = [&](const QString &query) {
            account.signIn();
            const QUrlQuery asked(browser.last()[0].toUrl());
            net.get(QNetworkRequest(QUrl(asked.queryItemValue(QStringLiteral("redirect_uri"), QUrl::FullyDecoded) + QStringLiteral("/?") + query
                                         + QStringLiteral("&state=") + asked.queryItemValue(QStringLiteral("state")))));
            QTRY_VERIFY(!account.isBusy());
        };
        answer(QStringLiteral("error=access_denied"));
        QCOMPARE(account.error(), QStringLiteral("Google didn't give access."));
        answer(QStringLiteral("code=abc"));
        QCOMPARE(account.error(), QStringLiteral("The API is disabled"));
        QVERIFY(!account.isSignedIn());
        account.signIn();
        account.cancel();
        QVERIFY(!account.isBusy());
        QVERIFY(account.error().isEmpty());
    }

    void testAccountCalendar()
    {
        FakeGoogle google;
        const QByteArray event = json("'start':{'dateTime':'2026-10-23T12:00:00Z'},'end':{'dateTime':'2026-10-23T13:00:00Z'}}");
        google.answers[QStringLiteral("/calendars/primary/events")] = {200, json("{'nextPageToken':'more','items':[{'id':'1','summary':'One',") + event + "]}"};
        google.answers[QStringLiteral("/calendars/primary/events#2")] = {200, json("{'items':[{'id':'2','summary':'Two',") + event + "]}"};
        TestAccount account;
        account.setServer(google.base());
        account.store = kStored;
        CalendarSource source;
        source.setAccount(&account);
        QCOMPARE(source.isConfigured(), false);
        account.setEnabled(true);
        QCOMPARE(source.isConfigured(), true);
        auto count = [&] { return source.occurrences(QDate(2026, 10, 1), QDate(2026, 10, 31)).size(); };
        QTRY_COMPARE(count(), 2);
        QCOMPARE(source.isOk(), true);

        // Google having a bad moment: a failed round, and the events stay.
        google.answers[QStringLiteral("/calendars/primary/events")] = {500, "{}"};
        source.refresh();
        QTRY_COMPARE(source.isOk(), false);
        QCOMPARE(count(), 2);
        QVERIFY(account.isSignedIn());

        // An expired token, and then a sign-in Google no longer accepts.
        google.answers[QStringLiteral("/calendars/primary/events")] = {401, "{}"};
        google.answers[QStringLiteral("/token")] = {400, json("{'error':'invalid_grant'}")};
        QSignalSpy spy(&source, &CalendarSource::changed);
        source.refresh();
        QVERIFY(spy.wait(3000));
        source.refresh();
        QTRY_VERIFY(source.needsSignIn());
        QCOMPARE(source.isConfigured(), false);
        QCOMPARE(count(), 0);
        QVERIFY(account.hasClient());
        QVERIFY(!account.store.contains("lasting"));
    }

    void testChangingLinksDuringADownload()
    {
        // The old link never answers; the new one is a working calendar.
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        QList<QTcpSocket *> held;
        connect(&server, &QTcpServer::newConnection, this, [&] { held << server.nextPendingConnection(); });
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("cal.ics"));
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(ics(kSingle));
        file.close();

        CalendarSource source;
        source.setTransferTimeout(300);
        source.setUrls({QStringLiteral("http://127.0.0.1:%1/cal.ics").arg(server.serverPort())});
        QTRY_VERIFY(!held.isEmpty());
        source.setUrls({QUrl::fromLocalFile(path).toString()});
        QTRY_VERIFY_WITH_TIMEOUT(source.occurrences(QDate(2026, 10, 1), QDate(2026, 10, 31)).size() == 1, 3000);
        QCOMPARE(source.isOk(), true);
    }
};

QTEST_GUILESS_MAIN(TestCalendar)
#include "tst_calendar.moc"
