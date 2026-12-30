#include <QDBusConnection>
#include <QProcess>
#include <QProcessEnvironment>
#include <QTemporaryDir>
#include <QTest>

// Runs the real program, on a private session bus and with a home of its own.
class TestInstance : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void secondIslandLeaves()
    {
        // Stands in for the island that is already open.
        QVERIFY(QDBusConnection::sessionBus().registerService(QStringLiteral("lu.waldrich.Island.Instance")));

        QTemporaryDir home;
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("QT_QPA_PLATFORM"), QStringLiteral("offscreen"));
        env.insert(QStringLiteral("HOME"), home.path());
        for (const auto *name : {"XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"})
            env.remove(QString::fromLatin1(name));

        QProcess island;
        island.setProcessEnvironment(env);
        island.start(QStringLiteral(ISLAND), QStringList());
        const bool left = island.waitForFinished(10000);
        if (!left) {
            island.kill();
            island.waitForFinished();
        }
        QVERIFY2(left, "a second island stayed open");
        QCOMPARE(island.exitStatus(), QProcess::NormalExit);
        QCOMPARE(island.exitCode(), 0);
    }
};

QTEST_GUILESS_MAIN(TestInstance)
#include "tst_instance.moc"
