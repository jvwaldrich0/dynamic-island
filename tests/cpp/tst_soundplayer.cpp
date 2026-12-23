#include "soundplayer.h"

#include <QFile>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

// With a made-up pw-play that notes what it's asked and goes on for a while, so nothing is heard.
class TestSoundPlayer : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    QString m_file;

    static QString read(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
    }
    QStringList asked() const { return read(m_dir.filePath(QStringLiteral("asked"))).split(QLatin1Char('\n'), Qt::SkipEmptyParts); }

private Q_SLOTS:
    void initTestCase()
    {
        QFile play(m_dir.filePath(QStringLiteral("pw-play")));
        QVERIFY(play.open(QIODevice::WriteOnly));
        play.write("#!/bin/sh\necho \"$@\" >> \"" + QFile::encodeName(m_dir.filePath(QStringLiteral("asked"))) + "\"\nexec sleep 5\n");
        play.close();
        QVERIFY(play.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        qputenv("PATH", QFile::encodeName(m_dir.path()) + ':' + qgetenv("PATH"));
        m_file = m_dir.filePath(QStringLiteral("a b.ogg"));
        QFile sound(m_file);
        QVERIFY(sound.open(QIODevice::WriteOnly));
    }

    void oneAtATimeUnlessReplaced()
    {
        SoundPlayer player;
        const QString url = QUrl::fromLocalFile(m_file).toString();
        QVERIFY(!player.chime(QString(), 50));
        QVERIFY(!player.chime(url + QStringLiteral("x"), 50));
        QVERIFY(!player.chime(url, 0, true));
        QVERIFY(player.chime(url, 50));
        QTRY_COMPARE(asked(), QStringList{QStringLiteral("--volume 0.50 ") + m_file});
        QVERIFY(!player.chime(url, 50));
        QVERIFY(player.chime(url, 80, true));
        QTRY_COMPARE(asked().size(), 2);
        // The first one was cut and is gone; the second still holds the place.
        QTRY_COMPARE(player.findChildren<QProcess *>().size(), 1);
        QVERIFY(!player.chime(url, 50));
    }

    void everySoundOnTheListHasItsFile()
    {
        const QString list = read(QStringLiteral(SOURCE_DIR "/qml/logic.js")).section(QStringLiteral("const SOUNDS = ["), 1).section(QStringLiteral("\n]"), 0, 0);
        auto keys = QRegularExpression(QStringLiteral("key: \"(\\w+)\"")).globalMatch(list);
        int found = 0;
        for (; keys.hasNext(); ++found) {
            const QString file = QStringLiteral(SOURCE_DIR "/data/chimes/") + keys.next().captured(1) + QStringLiteral(".ogg");
            QVERIFY2(QFile(file).size() > 1000, qPrintable(file));
        }
        QVERIFY(found >= 20);
    }
};

QTEST_GUILESS_MAIN(TestSoundPlayer)
#include "tst_soundplayer.moc"
