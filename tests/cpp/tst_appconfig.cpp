#include "appconfig.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

class TestAppConfig : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        // An installed island has its service here too: never ask the real systemctl to turn it on or off.
        qputenv("PATH", "/nonexistent");
    }

    void testCreatesPrivateFile()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("island.conf"));
        AppConfig config(path);
        QCOMPARE(config.path(), path);
        QVERIFY(QFile::exists(path));
        QCOMPARE(QFile::permissions(path) & (QFileDevice::ReadGroup | QFileDevice::ReadOther), QFileDevice::Permissions());
    }

    // Where systemd runs the session, its service starts it, and the entry of before goes.
    void testAutostartThroughTheService()
    {
        QTemporaryDir dir;
        const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
        const QString wants = config + QStringLiteral("/systemd/user/graphical-session.target.wants");
        const QString unit = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/systemd/user/waldrich-island.service");
        const auto write = [](const QString &path, const QByteArray &text) {
            QDir().mkpath(QFileInfo(path).path());
            QFile file(path);
            QVERIFY(file.open(QIODevice::WriteOnly));
            file.write(text);
            file.setPermissions(file.permissions() | QFileDevice::ExeOwner);
        };
        // Stands in for the real one, which would answer for this session.
        write(dir.filePath(QStringLiteral("systemctl")), "#!/bin/sh\ncase $2 in\nenable) mkdir -p '" + wants.toUtf8() + "'; ln -s /x '" + wants.toUtf8()
                  + "'/$3 ;;\ndisable) rm '" + wants.toUtf8() + "'/$3 ;;\nis-active) exit $INACTIVE ;;\nesac\n");
        write(unit, "");
        qputenv("PATH", dir.path().toUtf8() + ":/usr/bin:/bin");
        const QString entry = AppConfig::autostartPath();
        QFile::remove(entry);

        AppConfig island(dir.filePath(QStringLiteral("island.conf")));
        island.setAutostart(true);
        QVERIFY(island.autostart());
        QVERIFY(!QFile::exists(entry));
        write(entry, "[Desktop Entry]\n");
        island.setAutostart(false);
        QVERIFY(!island.autostart());
        QVERIFY(!QFile::exists(entry));

        qputenv("INACTIVE", "3");
        island.setAutostart(true);
        QVERIFY(QFile::exists(entry));
        island.setAutostart(false);
        QVERIFY(!island.autostart());
        qputenv("PATH", "/nonexistent");
        QFile::remove(unit);
    }

    void testAutostartToggle()
    {
        QTemporaryDir dir;
        AppConfig config(dir.filePath(QStringLiteral("island.conf")));
        const QString entry = AppConfig::autostartPath();
        QFile::remove(entry);
        QCOMPARE(config.autostart(), false);

        config.setAutostart(true);
        QCOMPARE(config.autostart(), true);
        QFile file(entry);
        QVERIFY(file.open(QIODevice::ReadOnly));
        QVERIFY(file.readAll().contains("Exec="));
        file.close();

        config.setAutostart(false);
        QCOMPARE(config.autostart(), false);
        QVERIFY(!QFile::exists(entry));
    }
};

QTEST_GUILESS_MAIN(TestAppConfig)
#include "tst_appconfig.moc"
