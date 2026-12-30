#include "waldrichlook.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include <cstdio>
#include <memory>

class TestWaldrichLook : public QObject
{
    Q_OBJECT

    std::unique_ptr<QTemporaryDir> m_home;

    QString path(const QString &name) const { return m_home->filePath(name); }
    void write(const QString &name, const QByteArray &text)
    {
        QFile file(path(name));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(text);
    }
    // A made-up waldrich-look.
    void command(const QByteArray &script, const QString &folder = QStringLiteral("bin"))
    {
        const QString name = folder + QStringLiteral("/waldrich-look");
        QDir().mkpath(path(folder));
        write(name, "#!/bin/sh\n" + script);
        QVERIFY(QFile::setPermissions(path(name), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
    }
    // Tells what's in the definition, like the real one, and counts its runs.
    void working(const QString &folder = QStringLiteral("bin"))
    {
        command("[ \"$*\" = 'show --json' ] || exit 2\necho run >> \"$HOME/runs\"\n"
                "[ -f \"$XDG_CONFIG_HOME/waldrich/appearance.json\" ] || { echo '{\"applied\": false}'; exit; }\n"
                "exec /bin/cat \"$XDG_CONFIG_HOME/waldrich/appearance.json\"\n", folder);
    }
    static QByteArray look(const QByteArray &mode, const QByteArray &accent = "#d97757")
    {
        return "{\"mode\": \"" + mode + "\", \"applied\": true, \"reducedMotion\": true, \"highContrast\": false,"
               "\"colors\": {\"accent\": \"" + accent + "\", \"onAccent\": \"#1d1d1f\", \"link\": \"#a34a2a\"}}";
    }
    // Replaced by a rename, as waldrich-look does.
    void apply(const QByteArray &json)
    {
        QVERIFY(QDir().mkpath(path(QStringLiteral("config/waldrich"))));
        write(QStringLiteral("config/waldrich/.new"), json);
        QCOMPARE(::rename(qPrintable(path(QStringLiteral("config/waldrich/.new"))), qPrintable(path(QStringLiteral("config/waldrich/appearance.json")))), 0);
    }
    int runs() const
    {
        QFile file(path(QStringLiteral("runs")));
        return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
    }
    static QString mode(const WaldrichLook &look) { return look.look().value(QStringLiteral("mode")).toString(); }

private Q_SLOTS:
    void init()
    {
        m_home = std::make_unique<QTemporaryDir>();
        QDir(m_home->path()).mkdir(QStringLiteral("bin"));
        QDir(m_home->path()).mkdir(QStringLiteral("config"));
        qputenv("HOME", m_home->path().toUtf8());
        qputenv("XDG_CONFIG_HOME", path(QStringLiteral("config")).toUtf8());
        qputenv("PATH", path(QStringLiteral("bin")).toUtf8());
    }

    void testReadsTheLookAtStart()
    {
        working();
        apply(look("light"));
        WaldrichLook watcher;
        QTRY_COMPARE(mode(watcher), QStringLiteral("light"));
        QCOMPARE(watcher.look().value(QStringLiteral("colors")).toMap().value(QStringLiteral("accent")).toString(), QStringLiteral("#d97757"));
        QCOMPARE(watcher.look().value(QStringLiteral("reducedMotion")).toBool(), true);
    }

    void testFindsItInLocalBin()
    {
        working(QStringLiteral(".local/bin"));
        apply(look("light"));
        WaldrichLook watcher;
        QTRY_COMPARE(mode(watcher), QStringLiteral("light"));
    }

    void testFollowsChanges()
    {
        working();
        apply(look("light"));
        WaldrichLook watcher;
        QTRY_COMPARE(mode(watcher), QStringLiteral("light"));
        const int before = runs();
        // Several at once are read once.
        apply(look("light", "#30d158"));
        apply(look("dark"));
        QTRY_COMPARE(mode(watcher), QStringLiteral("dark"));
        QTest::qWait(400);
        QCOMPARE(runs(), before + 1);
        apply(look("light"));
        QTRY_COMPARE(mode(watcher), QStringLiteral("light"));
        // Undone.
        QVERIFY(QFile::remove(path(QStringLiteral("config/waldrich/appearance.json"))));
        QTRY_VERIFY(watcher.look().isEmpty());
    }

    void testFolderMadeLater()
    {
        QVERIFY(QDir(path(QStringLiteral("config"))).removeRecursively());
        working();
        WaldrichLook watcher;
        QTRY_COMPARE(runs(), 1);
        QVERIFY(watcher.look().isEmpty());
        QVERIFY(QDir().mkpath(path(QStringLiteral("config"))));
        QTest::qWait(300);
        // Other things in the folder above don't run it.
        const int before = runs();
        write(QStringLiteral("config/kdeglobals"), "x");
        QTest::qWait(400);
        QCOMPARE(runs(), before);
        apply(look("light"));
        QTRY_COMPARE(mode(watcher), QStringLiteral("light"));
        // And again after it has gone.
        QVERIFY(QDir(path(QStringLiteral("config/waldrich"))).removeRecursively());
        QTRY_VERIFY(watcher.look().isEmpty());
        apply(look("dark"));
        QTRY_COMPARE(mode(watcher), QStringLiteral("dark"));
    }

    void testMissingOrBroken_data()
    {
        QTest::addColumn<QByteArray>("script");
        QTest::newRow("missing") << QByteArray();
        QTest::newRow("fails") << "echo '" + look("light") + "'\nexit 1\n";
        QTest::newRow("not JSON") << QByteArray("echo Traceback\n");
        QTest::newRow("not applied") << QByteArray("echo '{\"mode\": \"light\", \"applied\": false, \"colors\": {\"accent\": \"#d97757\", \"onAccent\": \"#1d1d1f\"}}'\n");
        QTest::newRow("no colours") << QByteArray("echo '{\"mode\": \"light\", \"applied\": true}'\n");
        QTest::newRow("bad colour") << "echo '" + look("light", "orange") + "'\n";
        QTest::newRow("bad mode") << "echo '" + look("sepia") + "'\n";
        QTest::newRow("hangs") << QByteArray("exec /bin/sleep 60\n");
    }
    // The look it had goes away, and comes back once the command works.
    void testMissingOrBroken()
    {
        QFETCH(QByteArray, script);
        working();
        apply(look("light"));
        WaldrichLook watcher;
        watcher.setTimeout(500);
        QTRY_COMPARE(mode(watcher), QStringLiteral("light"));
        if (script.isEmpty())
            QVERIFY(QFile::remove(path(QStringLiteral("bin/waldrich-look"))));
        else
            command(script);
        apply(look("light"));
        QTRY_VERIFY(watcher.look().isEmpty());
        working();
        apply(look("dark"));
        QTRY_COMPARE(mode(watcher), QStringLiteral("dark"));
    }
};

QTEST_GUILESS_MAIN(TestWaldrichLook)
#include "tst_waldrichlook.moc"
