#include <KPluginMetaData>
#include <QDir>
#include <QFile>
#include <QIcon>
#include <QImage>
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
