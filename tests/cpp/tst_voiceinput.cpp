#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

#include "voiceinput.h"

// A made-up Whisper: a script in place of its Python.
class TestVoiceInput : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;

    void python(const QByteArray &body)
    {
        const QString bin = m_home.filePath(QStringLiteral(".local/share/whisper/venv/bin"));
        QVERIFY(QDir().mkpath(bin));
        QFile file(bin + QStringLiteral("/python"));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        file.write("#!/bin/sh\nH='" + m_home.path().toUtf8() + "'\necho $$ >$H/pid\n" + body);
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }
    QByteArray noted(const char *name) const
    {
        QFile file(m_home.filePath(QString::fromLatin1(name)));
        return file.open(QIODevice::ReadOnly) ? file.readAll().trimmed() : QByteArray();
    }

private Q_SLOTS:
    void initTestCase() { qputenv("HOME", m_home.path().toUtf8()); }

    void withoutWhisper()
    {
        QVERIFY(!VoiceInput::available());
        QVERIFY(VoiceInput::missing().contains(QStringLiteral("waldrich-island-whisper")));
        VoiceInput voice;
        QSignalSpy failed(&voice, &VoiceInput::failed);
        voice.start();
        QCOMPARE(failed.count(), 1);
        QCOMPARE(voice.state(), QString());
    }

    void hears()
    {
        python("echo \"$1 $3 $4 $LD_LIBRARY_PATH\" >$H/args\necho '{\"level\": 0.5}'\nread -r l\necho '{\"writing\": true}'\nsleep 0.2\necho '{\"text\": \"Abra o Spotify.\"}'\n");
        QVERIFY(QDir().mkpath(m_home.filePath(QStringLiteral(".local/share/whisper/venv/lib/python3.14/site-packages/nvidia/cudnn/lib"))));
        QVERIFY(VoiceInput::available());
        VoiceInput voice;
        QSignalSpy heard(&voice, &VoiceInput::heard), failed(&voice, &VoiceInput::failed);
        voice.start({QStringLiteral("Dolphin"), QStringLiteral("Spotify")});
        QCOMPARE(voice.state(), QStringLiteral("listening"));
        QTRY_COMPARE(voice.level(), 0.5);
        voice.finish();
        QTRY_COMPARE(voice.state(), QStringLiteral("writing"));
        QTRY_COMPARE(heard.count(), 1);
        QCOMPARE(heard.at(0).at(0).toString(), QStringLiteral("Abra o Spotify."));
        QCOMPARE(voice.state(), QString());
        QVERIFY(noted("args").startsWith("-c pt Dolphin, Spotify "));
        QVERIFY(noted("args").endsWith("nvidia/cudnn/lib"));
        // Its end is not a failure.
        QTest::qWait(100);
        QCOMPARE(failed.count(), 0);
    }

    void cancelling()
    {
        python("exec sleep 30\n");
        QFile::remove(m_home.filePath(QStringLiteral("pid")));
        VoiceInput voice;
        QSignalSpy heard(&voice, &VoiceInput::heard), failed(&voice, &VoiceInput::failed);
        voice.start();
        QTRY_VERIFY(!noted("pid").isEmpty());
        voice.cancel();
        QCOMPARE(voice.state(), QString());
        QTRY_VERIFY(!QFile::exists(QStringLiteral("/proc/") + QString::fromLatin1(noted("pid"))));
        QCOMPARE(heard.count() + failed.count(), 0);
        // And again right after.
        voice.start();
        QCOMPARE(voice.state(), QStringLiteral("listening"));
    }

    void breaking()
    {
        python("echo 'Traceback' >&2\necho 'No module named numpy' >&2\nexit 1\n");
        VoiceInput voice;
        QSignalSpy failed(&voice, &VoiceInput::failed);
        voice.start();
        QTRY_COMPARE(failed.count(), 1);
        QCOMPARE(failed.at(0).at(0).toString(), QStringLiteral("No module named numpy"));
        QCOMPARE(voice.state(), QString());
    }
};

QTEST_GUILESS_MAIN(TestVoiceInput)
#include "tst_voiceinput.moc"
