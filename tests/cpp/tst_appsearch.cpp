#include <KPluginMetaData>
#include <KService>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVirtualObject>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QImage>
#include <QSettings>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "appsearch.h"

struct Match {
    QString id, title, icon;
    int kind;
    double relevance;
    QVariantMap more;
};
struct Recent {
    QString id, title, subtitle, icon;
    qlonglong time;
};
Q_DECLARE_METATYPE(Match)
Q_DECLARE_METATYPE(Recent)
QDBusArgument &operator<<(QDBusArgument &out, const Match &m)
{
    out.beginStructure();
    out << m.id << m.title << m.icon << m.kind << m.relevance << m.more;
    out.endStructure();
    return out;
}
const QDBusArgument &operator>>(const QDBusArgument &in, Match &) { return in; }
QDBusArgument &operator<<(QDBusArgument &out, const Recent &r)
{
    out.beginStructure();
    out << r.id << r.title << r.subtitle << r.icon << r.time;
    out.endStructure();
    return out;
}
const QDBusArgument &operator>>(const QDBusArgument &in, Recent &) { return in; }

// An app that answers as docs/protocol.md of Waldrich says, or never.
class FakeApp : public QDBusVirtualObject
{
public:
    QStringList asked;
    QList<Recent> recent;
    QString title;
    QString id = QStringLiteral("7");
    bool silent = false;

    explicit FakeApp(const QString &name)
        : m_name(name)
        , m_path(QLatin1Char('/') + name.section(QLatin1Char('.'), -1))
    {
        QDBusConnection::sessionBus().registerVirtualObject(m_path, this);
        QDBusConnection::sessionBus().registerService(name);
    }
    ~FakeApp() override
    {
        QDBusConnection::sessionBus().unregisterService(m_name);
        QDBusConnection::sessionBus().unregisterObject(m_path);
    }
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &bus) override
    {
        const QString method = message.member();
        QStringList words{method};
        for (const QVariant &one : message.arguments())
            words << one.toString();
        asked << words.join(QLatin1Char(' '));
        if (silent)
            return true;
        if (method == QLatin1String("Match"))
            bus.send(message.createReply(QVariant::fromValue(QList<Match>{{id, title, QStringLiteral("folder"), 30, 1, {}}})));
        else if (method == QLatin1String("Recent"))
            bus.send(message.createReply(QVariant::fromValue(recent)));
        else
            bus.send(message.createReply());
        return true;
    }

private:
    const QString m_name, m_path;
};

class TestAppSearch : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;

    void app(const QString &id, const QByteArray &more = {})
    {
        QDir().mkpath(m_home.filePath(QStringLiteral("data/applications")));
        QFile file(m_home.filePath(QStringLiteral("data/applications/") + id));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("[Desktop Entry]\nType=Application\nName=" + id.section(QLatin1Char('.'), 0, 0).toUtf8() + "\nIcon=folder\nExec=true\n" + more);
    }

    // One of KRunner's sources, at the path of FakeApp.
    void source(const QString &id, const QByteArray &more = {})
    {
        QDir().mkpath(m_home.filePath(QStringLiteral("data/krunner/dbusplugins")));
        QFile file(m_home.filePath(QStringLiteral("data/krunner/dbusplugins/") + id + QStringLiteral(".desktop")));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("[Desktop Entry]\nType=Service\nName=" + id.toUtf8() + "\nX-KDE-PluginInfo-Name=" + id.toUtf8() + "\nX-KDE-PluginInfo-EnabledByDefault=true\nX-Plasma-API=DBus\nX-Plasma-DBusRunner-Service=" + id.toUtf8()
                   + "\nX-Plasma-DBusRunner-Path=/" + id.section(QLatin1Char('.'), -1).toUtf8() + "\nX-Plasma-Request-Actions-Once=true\nX-Plasma-Runner-Min-Letter-Count=2\n" + more);
    }
    static QStringList titles(const QVariantList &list, const QString &runner = {})
    {
        QStringList out;
        for (const QVariant &one : list)
            if (runner.isEmpty() || one.toMap().value(QStringLiteral("runner")).toString() == runner)
                out << one.toMap().value(QStringLiteral("title")).toString();
        return out;
    }

private Q_SLOTS:
    void init() { QDir(m_home.filePath(QStringLiteral("data/krunner/dbusplugins"))).removeRecursively(); }

    void initTestCase()
    {
        qDBusRegisterMetaType<Match>();
        qDBusRegisterMetaType<QList<Match>>();
        qDBusRegisterMetaType<Recent>();
        qDBusRegisterMetaType<QList<Recent>>();
        // Nothing of the person running the tests: not their apps, nor what they use.
        qputenv("HOME", m_home.path().toUtf8());
        qputenv("XDG_DATA_HOME", m_home.filePath(QStringLiteral("data")).toUtf8());
        qputenv("XDG_CONFIG_HOME", m_home.filePath(QStringLiteral("config")).toUtf8());
        qputenv("XDG_CACHE_HOME", m_home.filePath(QStringLiteral("cache")).toUtf8());
        qputenv("XDG_STATE_HOME", m_home.filePath(QStringLiteral("state")).toUtf8());
        // A session can add the home folder to these too (a plugin in ~/.local does), and with it the apps there.
        qputenv("XDG_DATA_DIRS", "/usr/local/share:/usr/share");
        app(QStringLiteral("one.desktop"));
        app(QStringLiteral("two.desktop"));
        app(QStringLiteral("hidden.desktop"), "NoDisplay=true\n");
    }

    void anIconThatIsThere()
    {
        const QString icons = m_home.filePath(QStringLiteral("icons"));
        QVERIFY(QDir().mkpath(icons + QStringLiteral("/hicolor/16x16/apps")));
        QFile index(icons + QStringLiteral("/hicolor/index.theme"));
        QVERIFY(index.open(QIODevice::WriteOnly));
        index.write("[Icon Theme]\nName=hicolor\nDirectories=16x16/apps\n[16x16/apps]\nSize=16\nType=Fixed\n");
        index.close();
        QImage picture(16, 16, QImage::Format_ARGB32);
        picture.fill(Qt::red);
        QVERIFY(picture.save(icons + QStringLiteral("/hicolor/16x16/apps/island-test.png")));
        QIcon::setThemeSearchPaths({icons});
        QIcon::setThemeName(QStringLiteral("hicolor"));
        QCOMPARE(AppSearch::themeIcon({QStringLiteral("gone"), QStringLiteral("island-test")}), QStringLiteral("island-test"));
        QCOMPARE(AppSearch::themeIcon({QStringLiteral("gone")}), QString());
    }

    void gamesPlayedLast()
    {
        const auto game = [](const char *key, const char *name) { return QVariantMap{{QStringLiteral("key"), QLatin1String(key)}, {QStringLiteral("name"), QLatin1String(name)}}; };
        const QVariantList recent{game("steam:620", "Two Doors"), game("gog:9", "Nine Doors"), game("x", "")};
        const auto found = [&recent](const char *query) {
            QStringList keys;
            for (const QVariant &one : AppSearch::games(recent, QLatin1String(query)))
                keys << one.toMap().value(QStringLiteral("key")).toString();
            return keys;
        };
        QCOMPARE(found("doors"), QStringList({QStringLiteral("waldrich-games:steam:620"), QStringLiteral("waldrich-games:gog:9")}));
        QCOMPARE(found(" doors  TWO "), QStringList(QStringLiteral("waldrich-games:steam:620")));
        QCOMPARE(found("two nine"), QStringList());
        QCOMPARE(found("d"), QStringList()); // too little to say
        QCOMPARE(found("  "), QStringList());
    }

    void onlyAppsThatCanBeShown()
    {
        const QStringList ids{QStringLiteral("two.desktop"), QStringLiteral("gone.desktop"), QStringLiteral("hidden.desktop"), QStringLiteral("two.desktop"),
                              QStringLiteral("one.desktop")};
        const QVariantList list = AppSearch::apps(ids, 12);
        QCOMPARE(list.size(), 2);
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("title")).toString(), QStringLiteral("two"));
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("one.desktop"));
        QCOMPARE(AppSearch::apps(ids, 1).size(), 1);
    }

    void installedApps()
    {
        app(QStringLiteral("elsewhere.desktop"), "OnlyShowIn=GNOME;\n");
        QStringList keys;
        for (const QVariant &found : AppSearch::installed())
            keys << found.toMap().value(QStringLiteral("key")).toString();
        QVERIFY(keys.contains(QStringLiteral("one.desktop")) && keys.contains(QStringLiteral("two.desktop")));
        QVERIFY(!keys.contains(QStringLiteral("hidden.desktop")) && !keys.contains(QStringLiteral("elsewhere.desktop")));
    }

    void documentsByNameAndFolder()
    {
        const QString home = QDir::homePath();
        const QStringList paths{home + QStringLiteral("/Trip/Notes on Açaí.md"), QStringLiteral("/srv/trip/plan, 100%.md"), QStringLiteral("notes.md"), home + QStringLiteral("er/notes.md"),
                                QStringLiteral("/trip/deep/other.md")};
        const auto titles = [&](const QString &query, int most = 9) {
            QStringList list;
            for (const QVariant &found : AppSearch::documents(paths, query, most))
                list << found.toMap().value(QStringLiteral("title")).toString();
            return list;
        };
        // The newest first; only the last folder counts, and only whole paths.
        QCOMPARE(titles(QStringLiteral("trip")), QStringList({QStringLiteral("Notes on Açaí.md"), QStringLiteral("plan, 100%.md")}));
        QCOMPARE(titles(QStringLiteral("trip"), 1).size(), 1);
        QCOMPARE(titles(QStringLiteral("  TRIP   açaí ")), QStringList{QStringLiteral("Notes on Açaí.md")});
        QCOMPARE(titles(QStringLiteral("trip gone")), QStringList());
        for (const QString &query : {QString(), QStringLiteral("  "), QStringLiteral("n ")})
            QCOMPARE(titles(query), QStringList());
        const QVariantMap first = AppSearch::documents(paths, QStringLiteral("notes"), 9).at(0).toMap();
        QCOMPARE(first.value(QStringLiteral("subtitle")).toString(), QStringLiteral("~/Trip"));
        QCOMPARE(first.value(QStringLiteral("key")).toString(), QStringLiteral("waldrich-markdown:") + paths.at(0));
        QCOMPARE(AppSearch::documents(paths, QStringLiteral("notes"), 9).at(1).toMap().value(QStringLiteral("subtitle")).toString(), home + QStringLiteral("er"));
    }

    void opensARecentDocument()
    {
        // A stand-in for the app: it writes down what it was asked to open.
        const QString path = m_home.filePath(QStringLiteral("a, \"b\" $HOME %f.md")), opened = m_home.filePath(QStringLiteral("opened")), app = m_home.filePath(QStringLiteral("reader"));
        QFile script(app);
        QVERIFY(script.open(QIODevice::WriteOnly));
        script.write("#!/bin/sh\nprintf '%s|%s' $# \"$1\" > '" + opened.toUtf8() + "'\n");
        script.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        script.close();
        QDir().mkpath(m_home.filePath(QStringLiteral("config/waldrich-markdown")));
        QSettings(m_home.filePath(QStringLiteral("config/waldrich-markdown/waldrich-markdown.conf")), QSettings::IniFormat).setValue(QStringLiteral("recent"), QStringList{path});
        const auto find = [](AppSearch &search) {
            search.prepare();
            search.clear();
            search.setQuery(QStringLiteral("a, \"b\""));
            for (int i = 0; i < 100 && (i < 5 || search.querying()); ++i)
                QTest::qWait(50);
            for (const QVariant &result : search.results())
                if (result.toMap().value(QStringLiteral("runner")).toString() == QLatin1String("waldrich-markdown"))
                    return result.toMap().value(QStringLiteral("key")).toString();
            return QString();
        };
        AppSearch search;
        QCOMPARE(find(search), QString()); // The app isn't installed.
        QFile file(m_home.filePath(QStringLiteral("data/applications/lu.waldrich.Markdown.desktop")));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("[Desktop Entry]\nType=Application\nName=Waldrich Markdown\nIcon=folder\nExec=" + app.toUtf8() + " %f\n");
        file.close();
        QTRY_VERIFY_WITH_TIMEOUT(!find(search).isEmpty(), 10000);
        search.run(find(search));
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(opened) && QFileInfo(opened).size() > 0, 10000);
        QFile result(opened);
        QVERIFY(result.open(QIODevice::ReadOnly));
        QCOMPARE(QString::fromUtf8(result.readAll()), QStringLiteral("1|") + path);
    }

    void whatWasUsedLast()
    {
        const QByteArray tells = "X-Waldrich-Recent=true\n";
        FakeApp notes(QStringLiteral("test.Notes")), games(QStringLiteral("test.Games")), off(QStringLiteral("test.Off")), mute(QStringLiteral("test.Mute")), slow(QStringLiteral("test.Slow"));
        notes.recent = {{QStringLiteral("/a"), QStringLiteral("a"), QStringLiteral("~"), QStringLiteral("folder"), 30}, {QStringLiteral("/b"), QStringLiteral("b"), {}, {}, 10}, {QStringLiteral("/c"), QStringLiteral("c"), {}, {}, 0}};
        games.recent = {{QStringLiteral("g"), QStringLiteral("Two Doors"), {}, {}, 20}};
        off.recent = mute.recent = games.recent;
        slow.silent = true;
        source(QStringLiteral("test.Notes"), tells);
        source(QStringLiteral("test.Games"), tells);
        source(QStringLiteral("test.Off"), tells);
        source(QStringLiteral("test.Mute"));
        source(QStringLiteral("test.Slow"), tells);
        source(QStringLiteral("test.Gone"), tells); // not on the bus
        QDir().mkpath(m_home.filePath(QStringLiteral("config")));
        QFile chosen(m_home.filePath(QStringLiteral("config/krunnerrc")));
        QVERIFY(chosen.open(QIODevice::WriteOnly) && chosen.write("[Plugins]\ntest.OffEnabled=false\n") > 0);
        chosen.close();

        AppSearch search;
        QTest::qWait(100);
        QVERIFY(notes.asked.isEmpty()); // only when the search opens
        search.prepare();
        QTRY_COMPARE_WITH_TIMEOUT(titles(search.recent()), QStringList({QStringLiteral("a"), QStringLiteral("Two Doors"), QStringLiteral("b"), QStringLiteral("c")}), 1000);
        QCOMPARE(notes.asked, QStringList(QStringLiteral("Recent 5")));
        QVERIFY(off.asked.isEmpty() && mute.asked.isEmpty());
        search.run(search.recent().at(1).toMap().value(QStringLiteral("key")).toString());
        search.clear(); // as the island does
        QVERIFY(search.recent().isEmpty());
        QTRY_COMPARE(games.asked.last(), QStringLiteral("Run g "));

        // With nobody slow it doesn't wait, and there are few.
        QFile::remove(m_home.filePath(QStringLiteral("data/krunner/dbusplugins/test.Slow.desktop")));
        for (int i = 0; i < 9; ++i)
            notes.recent << Recent{QString::number(i), QString::number(i), {}, {}, 100 + i};
        games.recent.first().time = 500;
        search.prepare();
        QTRY_COMPARE_WITH_TIMEOUT(search.recent().size(), 5, 300);
        QCOMPARE(titles(search.recent()).first(), QStringLiteral("Two Doors"));

        search.clear();
        notes.asked.clear();
        search.setProperty("recents", false);
        search.prepare();
        QTest::qWait(200);
        QVERIFY(search.recent().isEmpty() && notes.asked.isEmpty());
    }

    void anAppInstalledMeanwhile()
    {
        AppSearch search;
        search.prepare();
        search.setQuery(QStringLiteral("zz"));
        QTRY_VERIFY_WITH_TIMEOUT(!search.querying(), 10000);
        search.clear();
        FakeApp app(QStringLiteral("test.New"));
        app.title = QStringLiteral("found");
        source(QStringLiteral("test.New"));
        search.prepare();
        search.setQuery(QStringLiteral("zz"));
        QTRY_COMPARE_WITH_TIMEOUT(titles(search.results(), QStringLiteral("test.New")), QStringList(QStringLiteral("found")), 5000);
    }

    void aSilentAppDoesntHoldTheSearch()
    {
        FakeApp app(QStringLiteral("test.Silent"));
        app.silent = true;
        source(QStringLiteral("test.Silent"));
        AppSearch search;
        search.prepare();
        for (const QString &query : {QStringLiteral("qqxzq"), QStringLiteral("qqxzqq")}) {
            search.setQuery(query);
            QVERIFY(search.querying());
            QTRY_VERIFY_WITH_TIMEOUT(!search.querying(), 1500);
            QCOMPARE(titles(search.results(), QStringLiteral("test.Silent")), QStringList());
            QVERIFY(!app.asked.isEmpty());
        }
    }

    // Whether the app is from before it answered by itself or after, its things show once.
    void onceWithTheAppsOwnAnswer()
    {
        FakeApp app(QStringLiteral("lu.waldrich.Markdown"));
        app.title = QStringLiteral("report.md");
        this->app(QStringLiteral("lu.waldrich.Markdown.desktop"));
        QDir().mkpath(m_home.filePath(QStringLiteral("config/waldrich-markdown")));
        QSettings(m_home.filePath(QStringLiteral("config/waldrich-markdown/waldrich-markdown.conf")), QSettings::IniFormat).setValue(QStringLiteral("recent"), QStringList(QStringLiteral("/srv/report.md")));
        QTRY_VERIFY(KService::serviceByDesktopName(QStringLiteral("lu.waldrich.Markdown")));
        AppSearch search;
        const auto found = [&search] {
            search.clear();
            search.prepare();
            search.setQuery(QStringLiteral("report"));
            (void)QTest::qWaitFor([&search] { return !search.querying(); }, 5000);
            return titles(search.results()).count(QStringLiteral("report.md"));
        };
        QCOMPARE(found(), 1);
        QVERIFY(app.asked.isEmpty());
        source(QStringLiteral("lu.waldrich.Markdown"));
        QCOMPARE(found(), 1);
        QVERIFY(!app.asked.isEmpty());
    }

    void theIslandsOwn()
    {
        const QVariantList own{QVariantMap{{QStringLiteral("key"), QStringLiteral("list")}, {QStringLiteral("title"), QStringLiteral("Qqshortcuts")}, {QStringLiteral("words"), QStringLiteral("keyboard atalhos")}}};
        const auto found = [&own](const char *query) { return AppSearch::owned(own, QLatin1String(query)).size(); };
        QVERIFY(found("qqshort") == 1 && found("Atal") == 1 && found("keyboard qqs") == 1);
        QVERIFY(found("qq") == 0 && found("board") == 0 && found("other") == 0);
        AppSearch search;
        search.setProperty("own", own);
        search.prepare();
        search.setQuery(QStringLiteral("qqshortcuts"));
        QTRY_VERIFY_WITH_TIMEOUT(!search.results().isEmpty(), 5000);
        const QVariantMap first = search.results().first().toMap();
        QCOMPARE(first.value(QStringLiteral("title")).toString(), QStringLiteral("Qqshortcuts"));
        QSignalSpy chosen(&search, &AppSearch::ownChosen);
        search.run(first.value(QStringLiteral("key")).toString());
        QCOMPARE(chosen.value(0).value(0).toString(), QStringLiteral("list"));
    }

    // As Baloo's runner names them, by their address.
    void opensWhatAnotherSourceFound()
    {
        FakeApp files(QStringLiteral("test.Files"));
        files.id = QStringLiteral("file:///srv/a%20plan.txt");
        files.title = QStringLiteral("qqplan.txt");
        source(QStringLiteral("test.Files"), "X-Plasma-Runner-Unique-Results=true\n");
        AppSearch search;
        search.prepare();
        search.setQuery(QStringLiteral("qqplan"));
        QTRY_COMPARE_WITH_TIMEOUT(titles(search.results(), QStringLiteral("test.Files")).size(), 1, 5000);
        for (const QVariant &one : search.results())
            if (one.toMap().value(QStringLiteral("runner")).toString() == QStringLiteral("test.Files"))
                search.run(one.toMap().value(QStringLiteral("key")).toString());
        QTRY_VERIFY(files.asked.contains(QStringLiteral("Run file:///srv/a%20plan.txt ")));
    }

    // There is no Baloo on this bus.
    void filesWithoutTheIndex()
    {
        QDir().mkpath(m_home.filePath(QStringLiteral("Papers/Qqlighthouse")));
        QDir().mkpath(m_home.filePath(QStringLiteral("Kept out")));
        for (const char *name : {"Papers/qqlighthouse plan.txt", "Kept out/qqlighthouse.txt"}) {
            QFile file(m_home.filePath(QLatin1String(name)));
            QVERIFY(file.open(QIODevice::WriteOnly));
        }
        const auto config = [this](const char *name, const QByteArray &text) {
            QDir().mkpath(m_home.filePath(QStringLiteral("config")));
            QFile file(m_home.filePath(QStringLiteral("config/") + QLatin1String(name)));
            QVERIFY(file.open(QIODevice::WriteOnly) && file.write(text) >= 0);
        };
        config("baloofilerc", "[Basic Settings]\nIndexing-Enabled=false\n[General]\nexclude folders[$e]=$HOME/Kept out/\n");
        AppSearch search;
        const auto found = [&search] {
            search.clear();
            search.prepare();
            search.setQuery(QStringLiteral("qqlight"));
            (void)QTest::qWaitFor([&search] { return !search.querying(); }, 5000);
            return titles(search.results(), QStringLiteral("files"));
        };
        QCOMPARE(found(), QStringList({QStringLiteral("Qqlighthouse"), QStringLiteral("qqlighthouse plan.txt")}));
        const QVariantMap first = search.results().first().toMap();
        QCOMPARE(first.value(QStringLiteral("subtitle")).toString(), QStringLiteral("~/Papers"));
        QCOMPARE(first.value(QStringLiteral("icon")).toString(), QStringLiteral("folder"));
        QVERIFY(first.value(QStringLiteral("near")).toBool());
        QVERIFY(search.note().startsWith(QStringLiteral("The file index is off: only names")));
        // Switched off here, or the files in KRunner itself.
        search.setProperty("files", false);
        QCOMPARE(found(), QStringList());
        QCOMPARE(search.note(), QStringLiteral("The file index is off, so files aren't searched"));
        search.setProperty("files", true);
        config("krunnerrc", "[Plugins]\nbaloosearchEnabled=false\n");
        QCOMPARE(found(), QStringList());
        QCOMPARE(search.note(), QString());
        // On, but it isn't running.
        config("krunnerrc", "");
        config("baloofilerc", "[Basic Settings]\nIndexing-Enabled=true\n");
        found();
        QTRY_COMPARE(titles(search.results(), QStringLiteral("files")).size(), 3);
    }

    void neverAsRoot()
    {
        if (!KPluginMetaData::findPluginById(QStringLiteral("kf6/krunner"), QStringLiteral("krunner_shell")).isValid())
            QSKIP("KRunner's command line isn't installed");
        AppSearch search;
        search.prepare();
        const auto commands = [&search](const char *query) {
            search.setQuery(QLatin1String(query));
            QTest::qWait(100);
            (void)QTest::qWaitFor([&search] { return !search.querying(); }, 5000);
            return titles(search.results(), QStringLiteral("krunner_shell")).size();
        };
        QCOMPARE(commands("ls -la"), 1);
        QCOMPARE(search.results().first().toMap().value(QStringLiteral("runner")).toString(), QStringLiteral("krunner_shell"));
        QVERIFY(!search.note().contains(QStringLiteral("root")));
        QCOMPARE(commands("sh -c 'sudo true'"), 0);
        QVERIFY(search.note().contains(QStringLiteral("root")));
    }

    void findsAndForgets()
    {
        if (!KPluginMetaData::findPluginById(QStringLiteral("kf6/krunner"), QStringLiteral("calculator")).isValid())
            QSKIP("KRunner's calculator isn't installed");
        AppSearch search;
        search.prepare();
        search.setQuery(QStringLiteral("7*6"));
        const auto answer = [&search] {
            for (const QVariant &result : search.results()) {
                if (result.toMap().value(QStringLiteral("runner")).toString() == QLatin1String("calculator"))
                    return result.toMap().value(QStringLiteral("title")).toString();
            }
            return QString();
        };
        QTRY_COMPARE_WITH_TIMEOUT(answer(), QStringLiteral("42"), 10000);
        search.clear();
        QVERIFY(search.query().isEmpty());
        QVERIFY(search.results().isEmpty());
    }
};

QTEST_MAIN(TestAppSearch)
#include "tst_appsearch.moc"
