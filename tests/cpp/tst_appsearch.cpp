#include <KPluginMetaData>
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

private Q_SLOTS:
    void initTestCase()
    {
        // Nothing of the person running the tests: not their apps, nor what they use.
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
