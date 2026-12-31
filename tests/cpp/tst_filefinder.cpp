#include "appsearch.h"
#include "filefinder.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

// In a folder of its own: never the files of who runs it.
class TestFileFinder : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;

    void file(const QString &path)
    {
        const QString whole = m_home.filePath(path);
        QVERIFY(QDir().mkpath(whole.section(u'/', 0, -2)));
        QFile file(whole);
        QVERIFY(file.open(QIODevice::WriteOnly));
    }
    QStringList found(const FileFinder &finder, const QString &query, int most = 9) const
    {
        QStringList out;
        for (const auto &one : finder.match(query, most))
            out << one.path.mid(m_home.path().size() + 1);
        return out;
    }
    static void wait(FileFinder &finder) { QTRY_VERIFY_WITH_TIMEOUT(!finder.looking(), 5000); }

private Q_SLOTS:
    void initTestCase()
    {
        for (const char *path : {"plan.txt", "Trips/Porto/Plan of Porto.md", "Trips/a plane.png", "Trips/Açaí.txt", "Trips/explanation.txt", ".secret/plan b.txt", "Trips/.plan", "app/node_modules/plan/index.js",
                                 "1/2/3/4/5/6/7/deep plan.txt", "1/2/3/4/5/6/7/8/too deep plan.txt", "Private/plan c.txt", "Private too/plan d.txt"})
            file(QString::fromUtf8(path));
        QVERIFY(QDir().mkpath(m_home.filePath(u"Plan"_s)));
        QVERIFY(QFile::link(u"/usr/share"_s, m_home.filePath(u"plan elsewhere"_s)));
    }

    void byNameTheNearestFirst()
    {
        FileFinder finder;
        QVERIFY(found(finder, u"plan"_s).isEmpty());
        finder.start(m_home.path(), {m_home.filePath(u"Private"_s)});
        QVERIFY(finder.looking());
        wait(finder);
        QVERIFY(!finder.cut());
        QStringList all = found(finder, u"plan"_s);
        QCOMPARE(all.first(), u"Plan"_s); // the whole name
        QCOMPARE(all.at(1), u"plan.txt"_s);
        QCOMPARE(all.last(), u"Trips/explanation.txt"_s); // only in the middle of a word
        all.sort();
        QStringList wanted{u"Plan"_s, u"plan.txt"_s, u"Private too/plan d.txt"_s, u"Trips/a plane.png"_s, u"Trips/explanation.txt"_s, u"Trips/Porto/Plan of Porto.md"_s, u"1/2/3/4/5/6/7/deep plan.txt"_s};
        wanted.sort();
        QCOMPARE(all, wanted);
        QCOMPARE(found(finder, u" PORTO  plan "_s), QStringList(u"Trips/Porto/Plan of Porto.md"_s));
        QCOMPARE(found(finder, u"acai"_s), QStringList(u"Trips/Açaí.txt"_s));
        QCOMPARE(found(finder, u"plan"_s, 2).size(), 2);
        QVERIFY(found(finder, u"p"_s).isEmpty());
        // A folder is found itself.
        QVERIFY(finder.match(u"porto"_s, 9).first().folder);
        finder.clear();
        QVERIFY(found(finder, u"plan"_s).isEmpty());
    }

    void stopsInTime()
    {
        FileFinder finder;
        finder.start(m_home.path(), {}, {.depth = 8, .most = 5, .ms = 5000});
        wait(finder);
        QVERIFY(finder.cut());
        QVERIFY(found(finder, u"plan"_s).size() <= 5);
        finder.clear();
        finder.start(m_home.path(), {}, {.depth = 1, .most = 1000, .ms = 5000});
        wait(finder);
        QCOMPARE(found(finder, u"plan"_s), QStringList({u"Plan"_s, u"plan.txt"_s}));
        finder.clear();
        for (int i = 0; i < 3000; ++i)
            file(u"many/%1/x%2"_s.arg(i / 30).arg(i));
        QElapsedTimer time;
        time.start();
        finder.start(m_home.path(), {}, {.depth = 8, .most = 100000, .ms = 0});
        wait(finder);
        QVERIFY(finder.cut() && time.elapsed() < 1000);
        // Given up in the middle: nothing comes in after.
        finder.clear();
        finder.start(m_home.path());
        finder.clear();
        QTest::qWait(200);
        QVERIFY(!finder.looking() && found(finder, u"plan"_s).isEmpty());
    }

    void notTheNetwork()
    {
        const QStringList away = FileFinder::remote("22 1 8:1 / / rw - ext4 /dev/a rw\n"
                                                    "30 22 0:40 / /home/a/My\\040Server rw shared:5 - nfs4 host:/x rw\n"
                                                    "31 22 0:41 / /home/a/phone rw - fuse.sshfs a@b:/ rw\n"
                                                    "32 22 8:2 / /home/a/Disk rw - btrfs /dev/b rw\n"
                                                    "33 22 0:42 / /home/a/share rw - cifs //host/x rw\n"
                                                    "34 22 0:43 / /home/a/later rw - autofs systemd-1 rw\n"
                                                    "broken\n\n");
        QCOMPARE(away, QStringList({u"/home/a/My Server"_s, u"/home/a/phone"_s, u"/home/a/share"_s, u"/home/a/later"_s}));
        QVERIFY(FileFinder::in(away, u"/home/a/phone"_s) && FileFinder::in(away, u"/home/a/phone/x"_s));
        QVERIFY(!FileFinder::in(away, u"/home/a/phones"_s) && !FileFinder::in(away, u"/home/a"_s));
        QVERIFY(FileFinder::in({u"/"_s}, u"/x"_s));
        // A home folder that's away itself isn't looked through.
        FileFinder finder;
        finder.start(m_home.path(), {m_home.path()});
        wait(finder);
        QVERIFY(found(finder, u"plan"_s).isEmpty());
    }

    void commands()
    {
        for (const char *yes : {"ls -la", "git log --oneline", "cat ~/a.txt", "tar xf ./a.tar", "ls | wc", "make && ./run", "~/bin/run now", "echo $HOME", "du -sh /var"})
            QVERIFY2(AppSearch::isCommand(QLatin1StringView(yes)), yes);
        for (const char *no : {"", "file manager", "htop", "7 * 6", "open-source notes", "12 km in miles", "budget 2027", "well-known names", "Ana"})
            QVERIFY2(!AppSearch::isCommand(QLatin1StringView(no)), no);
        for (const char *yes : {"sudo ls", "ls; sudo rm x", "/usr/bin/pkexec a", "su", "doas -s", "sh -c 'sudo ls'", "true && run0 ls"})
            QVERIFY2(AppSearch::wantsRoot(QLatin1StringView(yes)), yes);
        for (const char *no : {"pseudo", "sudoku", "sum", "ls summer", "suite"})
            QVERIFY2(!AppSearch::wantsRoot(QLatin1StringView(no)), no);
    }

    void theOrder()
    {
        const auto one = [](const char *runner, const char *title, const char *subtitle = "") {
            return QVariantMap{{u"key"_s, QString(QLatin1StringView(runner) + u':' + QString::fromUtf8(title))}, {u"runner"_s, QLatin1StringView(runner)}, {u"title"_s, QString::fromUtf8(title)}, {u"subtitle"_s, QString::fromUtf8(subtitle)}};
        };
        const auto titles = [](const QVariantList &list) {
            QStringList out;
            for (const QVariant &one : list)
                out << one.toMap().value(u"title"_s).toString() + (one.toMap().value(u"near"_s).toBool() ? u"+"_s : QString());
            return out;
        };
        const QVariantList found{one("krunner_services", "Slack"), one("krunner_services", "Zen", "Web Browser"), one("krunner_appstream", "Get Browser"), one("krunner_shell", "Run browser"), one("krunner_webshortcuts", "Search for browser"),
                                 one("baloosearch", "my browser.txt"), one("baloosearch", "abrowser.txt"), one("windows", "Bröwser")};
        QCOMPARE(titles(AppSearch::ranked(found, u" browser "_s)),
                 QStringList({u"Bröwser+"_s, u"Zen+"_s, u"my browser.txt+"_s, u"Slack"_s, u"abrowser.txt"_s, u"Get Browser"_s, u"Run browser"_s, u"Search for browser"_s}));
        // Of two just as good, the app.
        QCOMPARE(titles(AppSearch::ranked({one("files", "Notes"), one("krunner_services", "Notes")}, u"notes"_s)), QStringList({u"Notes+"_s, u"Notes+"_s}));
        QCOMPARE(AppSearch::ranked({one("files", "Notes"), one("krunner_services", "Notes")}, u"notes"_s).first().toMap().value(u"runner"_s).toString(), u"krunner_services"_s);
        QCOMPARE(titles(AppSearch::ranked({one("krunner_services", "Tools"), one("krunner_shell", "Run ls -la")}, u"ls -la"_s)).first(), u"Run ls -la+"_s);
        QCOMPARE(titles(AppSearch::ranked({one("krunner_services", "Tools"), one("calculator", "42")}, u"6*7"_s)).first(), u"42+"_s);

        // What's on show stays where it is, and what's gone is gone.
        const QVariantList shown{one("a", "2"), one("a", "gone"), one("a", "1")};
        QCOMPARE(titles(AppSearch::settled(shown, {one("a", "best"), one("a", "1"), one("a", "2"), one("a", "new")})), QStringList({u"2"_s, u"1"_s, u"best"_s, u"new"_s}));
    }
};

QTEST_GUILESS_MAIN(TestFileFinder)
#include "tst_filefinder.moc"
