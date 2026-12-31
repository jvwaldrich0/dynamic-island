#include "songfinder.h"

#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

// A made-up recorder and a made-up SongRec, that note how they were called.
class TestSongFinder : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;
    QByteArray m_path;

    QString at(const char *name) const { return m_home.filePath(QString::fromLatin1(name)); }
    QByteArray noted(const char *name) const
    {
        QFile file(at(name));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    }
    void program(const char *name, const QByteArray &body)
    {
        QFile file(at("bin/") + QString::fromLatin1(name));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        file.write("#!/bin/sh\nH='" + m_home.path().toUtf8() + "'\n" + body);
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }
    // Plays this and goes on until it's stopped.
    void parec(const QByteArray &file, const QByteArray &then = "exec sleep 30\n") { program("parec", "echo \"$@\" >$H/recorder\necho $$ >$H/pid\ncat $H/" + file + "\n" + then); }
    void songrec(const QByteArray &body = "cat $H/answer\n") { program("songrec", "echo \"$1 $2\" >$H/asked\ncat \"$2\" >$H/heard\ncat \"$2\" >$H/again\nreadlink \"$2\" >$H/where\n" + body); }
    bool recording() const { return QFile::exists(u"/proc/"_s + QString::fromLatin1(noted("pid").trimmed()) + u"/exe"_s); }

private Q_SLOTS:
    void initTestCase()
    {
        QDir(m_home.path()).mkdir(u"bin"_s);
        m_path = qgetenv("PATH");
        for (const auto &tool : {"cat", "sleep", "readlink"})
            QFile::link(u"/usr/bin/"_s + QString::fromLatin1(tool), at("bin/") + QString::fromLatin1(tool));
        // Eleven seconds, and one, of a square wave; and eleven of nothing.
        QByteArray loud;
        for (int i = 0; i < SongFinder::kRate * 11; ++i)
            loud += i / 40 % 2 ? QByteArray("\x00\x20", 2) : QByteArray("\x00\xe0", 2);
        for (const auto &[name, data] : {std::pair("loud", loud), std::pair("short", loud.left(32000)), std::pair("silent", QByteArray(loud.size(), '\0'))}) {
            QFile file(at(name));
            QVERIFY(file.open(QIODevice::WriteOnly));
            file.write(data);
        }
        QFile answer(at("answer"));
        QVERIFY(answer.open(QIODevice::WriteOnly));
        answer.write("{\"matches\":[{}],\"track\":{\"title\":\"Paper  <b>Lanterns</b>\",\"subtitle\":\"The Quiet Hours\",\"key\":\"1\",\"url\":\"https://www.shazam.com/track/1/paper\"}}");
    }
    void init()
    {
        qputenv("PATH", at("bin").toUtf8());
        for (const char *name : {"bin/parec", "bin/songrec", "recorder", "pid", "asked", "heard", "again", "where"})
            QFile::remove(at(name));
    }
    void cleanup() { qputenv("PATH", m_path); }

    void theAnswer()
    {
        const auto good = SongFinder::read(noted("answer"));
        QCOMPARE(good.title, u"Paper <b>Lanterns</b>"_s);
        QCOMPARE(good.artist, u"The Quiet Hours"_s);
        QCOMPARE(good.link, u"https://www.shazam.com/track/1/paper"_s);
        for (const char *bad : {"", "null", "[]", "{\"matches\":[]}", "{\"track\":[]}", "{\"track\":{\"title\":3}}", "<html>"})
            QVERIFY2(SongFinder::read(bad).title.isEmpty(), bad);
        for (const char *link : {"http://www.shazam.com/1", "file:///etc/passwd", "javascript:alert(1)", "https://", "https://me:pw@example.com/", "//example.com", "https://a b"})
            QCOMPARE(SongFinder::read("{\"track\":{\"title\":\"a\",\"url\":\"" + QByteArray(link) + "\"}}").link, QString());
        QCOMPARE(SongFinder::read("{\"track\":{\"title\":\"" + QByteArray(5000, 'a') + "\"}}").title.size(), 300);
    }
    void whatIsMissing()
    {
        SongFinder finder;
        QVERIFY(finder.missing().contains("songrec"_L1));
        finder.start();
        QCOMPARE(finder.state(), QString());
        songrec();
        finder.look();
        QVERIFY(finder.missing().contains("parec"_L1));
        parec("loud");
        finder.look();
        QCOMPARE(finder.missing(), QString());
        // Nothing has been started by looking.
        QVERIFY(noted("recorder").isEmpty() && noted("asked").isEmpty());
    }
    void recognises()
    {
        parec("loud");
        songrec();
        SongFinder finder;
        QSignalSpy states(&finder, &SongFinder::stateChanged);
        finder.start();
        QCOMPARE(finder.state(), u"listening"_s);
        QTRY_COMPARE(finder.title(), u"Paper <b>Lanterns</b>"_s);
        QCOMPARE(states.count(), 3);
        QCOMPARE(finder.state(), QString());
        QCOMPARE(finder.problem(), QString());
        // What the computer plays, by name, and never what a recorder takes by itself.
        QVERIFY2(noted("recorder").startsWith("--device=@DEFAULT_MONITOR@ --raw --format=s16le --rate=16000 --channels=1 "), noted("recorder").constData());
        QVERIFY(!recording());
        // From memory, and as a whole each time it's opened.
        QCOMPARE(noted("asked").trimmed(), QByteArray("audio-file-to-recognized-song /proc/self/fd/3"));
        QVERIFY2(noted("where").startsWith("/memfd:"), noted("where").constData());
        const QByteArray heard = noted("heard");
        QCOMPARE(noted("again"), heard);
        QCOMPARE(heard.size(), 44 + SongFinder::kRate * 2 * SongFinder::kListenMs / 1000);
        QCOMPARE(heard, SongFinder::wav(noted("loud").left(heard.size() - 44)));
        QVERIFY(heard.startsWith("RIFF") && heard.mid(8, 8) == "WAVEfmt ");
        finder.clear();
        QVERIFY(finder.title().isEmpty() && finder.link().isEmpty());
    }
    void theMicrophoneOnlyWhenChosen()
    {
        parec("loud");
        songrec();
        SongFinder finder;
        finder.setProperty("microphone", true);
        finder.start();
        QTRY_VERIFY(!finder.title().isEmpty());
        QVERIFY(noted("recorder").startsWith("--device=@DEFAULT_SOURCE@ "));
    }
    void nothingToHear()
    {
        songrec();
        SongFinder finder;
        QSignalSpy answered(&finder, &SongFinder::answered);
        for (const char *sound : {"silent", "short"}) {
            parec(sound);
            answered.clear();
            finder.start();
            QTRY_VERIFY_WITH_TIMEOUT(!finder.problem().isEmpty(), SongFinder::kListenMs + 4000);
            QVERIFY2(finder.problem().contains("Nothing was sent"_L1), qPrintable(finder.problem()));
            QVERIFY(noted("asked").isEmpty());
            QTRY_VERIFY(!recording());
        }
    }
    void goesWrong()
    {
        SongFinder finder;
        // The recorder has no output to listen to.
        program("parec", "exit 1\n");
        songrec();
        finder.start();
        QTRY_VERIFY(finder.problem().contains("couldn't be heard"_L1));
        QVERIFY(noted("asked").isEmpty());
        parec("loud");
        songrec("exit 1\n");
        finder.start();
        QTRY_VERIFY(finder.problem().contains("couldn't be asked"_L1));
        songrec("echo '{\"matches\":[],\"timestamp\":1}'\n");
        finder.start();
        QTRY_COMPARE(finder.problem(), u"It wasn't recognised."_s);
        QCOMPARE(finder.state(), QString());
    }
    void stopping()
    {
        parec("short");
        songrec("exec sleep 30\n");
        auto finder = std::make_unique<SongFinder>();
        QSignalSpy answered(finder.get(), &SongFinder::answered);
        finder->start();
        QTRY_VERIFY(finder->progress() > 0.05);
        answered.clear();
        finder->stop();
        QCOMPARE(finder->state(), QString());
        QTRY_VERIFY(!recording());
        // While Shazam is asked.
        parec("loud");
        finder->start();
        QTRY_COMPARE(finder->state(), u"asking"_s);
        QVERIFY(!recording());
        finder->stop();
        QTest::qWait(100);
        QCOMPARE(finder->state(), QString());
        QVERIFY(finder->title().isEmpty() && finder->problem().isEmpty());
        // Turned off in the settings in the middle.
        parec("short");
        QFile::remove(at("pid"));
        finder->start();
        QTRY_VERIFY(!noted("pid").isEmpty());
        finder.reset();
        QTRY_VERIFY(!recording());
    }
};

QTEST_GUILESS_MAIN(TestSongFinder)
#include "tst_songfinder.moc"
