#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "claudechat.h"

// A made-up Claude Code: it notes how it was started and what it was asked, and answers from a script.
class TestClaudeChat : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;

    QString path(const char *name) const { return m_home.filePath(QString::fromLatin1(name)); }
    QByteArray noted(const char *name) const
    {
        QFile file(path(name));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    }
    void claude(const QByteArray &body)
    {
        QFile::remove(path("args"));
        QFile::remove(path("asked"));
        QFile file(path("bin/claude"));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        file.write("#!/bin/sh\nH='" + m_home.path().toUtf8() + "'\nprintf '%s\\n' \"$@\" >>$H/args\necho started >>$H/args\n"
                   "echo \"key=[$ANTHROPIC_API_KEY] in=$PWD\" >$H/env\n" + body);
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }
    static QByteArray event(const QByteArray &json, const QByteArray &parent = "null")
    {
        return "{\"type\":\"stream_event\",\"parent_tool_use_id\":" + parent + ",\"event\":" + json + "}";
    }
    static QByteArray words(const QByteArray &text) { return event("{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"" + text + "\"}}"); }
    static QByteArray block(const QByteArray &type) { return event("{\"type\":\"content_block_start\",\"content_block\":{\"type\":\"" + type + "\"}}"); }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(QDir().mkpath(path("bin")));
        qputenv("HOME", m_home.path().toUtf8());
        qputenv("XDG_CACHE_HOME", path("cache").toUtf8());
        qputenv("PATH", (path("bin") + QStringLiteral(":/usr/bin:/bin")).toUtf8());
        qputenv("ANTHROPIC_API_KEY", "secret");
    }

    void onlyWithClaudeCode()
    {
        QFile::remove(path("bin/claude"));
        const QByteArray before = qgetenv("PATH");
        qputenv("PATH", path("bin").toUtf8());
        ClaudeChat chat;
        if (QFile::exists(QStringLiteral("/usr/local/bin/claude")))
            QSKIP("Claude Code is installed for everyone here");
        QVERIFY(!chat.available());
        claude("");
        QSignalSpy spy(&chat, &ClaudeChat::availableChanged);
        chat.look();
        QVERIFY(chat.available());
        QCOMPARE(spy.count(), 1);
        qputenv("PATH", before);
    }

    void asksAndGoesOn()
    {
        const QByteArray answer = "echo '{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"claude-sonnet-5-6\"}'\n"
                                  "while read -r l; do printf '%s\\n' \"$l\" >>$H/asked\n"
                                  "echo '" + block("text") + "'\necho '" + words("Can") + "'\necho '" + words("berra") + "'\n"
                                  "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"Canberra\"}'\ndone\n";
        claude(answer);
        ClaudeChat chat;
        QSignalSpy finished(&chat, &ClaudeChat::finished);
        chat.ask(QStringLiteral("Capital \"of\"\nAustralia?"), QStringLiteral("Before. "));
        QVERIFY(chat.busy());
        QCOMPARE(chat.stage(), QStringLiteral("thinking"));
        QTRY_COMPARE(finished.count(), 1);
        QCOMPARE(finished.at(0).at(0).toString(), QString());
        QCOMPARE(chat.answer(), QStringLiteral("Canberra"));
        QCOMPARE(chat.model(), QStringLiteral("claude-sonnet-5-6"));
        QVERIFY(!chat.busy());
        // The newest Sonnet, nothing of this computer, nothing kept, and the plan instead of a key.
        const QList<QByteArray> args = noted("args").split('\n');
        QCOMPARE(args.value(args.indexOf("--model") + 1), "sonnet");
        QCOMPARE(args.value(args.indexOf("--tools") + 1), "WebSearch");
        for (const char *flag : {"-p", "--safe-mode", "--strict-mcp-config", "--no-session-persistence"})
            QVERIFY2(args.contains(flag), flag);
        QVERIFY(noted("env").startsWith("key=[] in=" + path("cache").toUtf8()));
        QVERIFY(noted("asked").contains("Before. Capital \\\"of\\\"\\nAustralia?"));

        // The same one goes on, and remembers by itself.
        chat.ask(QStringLiteral("And Peru?"), QStringLiteral("Before. "));
        QTRY_COMPARE(finished.count(), 2);
        QCOMPARE(noted("args").count("started"), 1);
        QVERIFY(noted("asked").contains("\"And Peru?\""));

        // Stopped: another one starts for the next question.
        chat.stop();
        chat.ask(QStringLiteral("Chile?"));
        QTRY_COMPARE(finished.count(), 3);
        QCOMPARE(noted("args").count("started"), 2);
    }

    void stopping()
    {
        claude("read -r l\necho '" + words("Half") + "'\nsleep 20\n");
        ClaudeChat chat;
        QSignalSpy finished(&chat, &ClaudeChat::finished);
        chat.ask(QStringLiteral("x"));
        QTRY_COMPARE(chat.answer(), QStringLiteral("Half"));
        QCOMPARE(chat.stage(), QStringLiteral("writing"));
        chat.stop();
        QVERIFY(!chat.busy());
        QCOMPARE(chat.answer(), QStringLiteral("Half"));
        QTest::qWait(100);
        QCOMPARE(finished.count(), 0);
    }

    void stages()
    {
        claude("sleep 20\n");
        ClaudeChat chat;
        // Nothing asked: nothing to show.
        chat.read(words("late"));
        QCOMPARE(chat.answer(), QString());
        chat.ask(QStringLiteral("x"));
        chat.read(block("text"));
        chat.read(words("Let me look."));
        QCOMPARE(chat.stage(), QStringLiteral("writing"));
        chat.read(block("server_tool_use"));
        QCOMPARE(chat.stage(), QStringLiteral("searching"));
        chat.read(event("{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"inner\"}}", "\"toolu_1\""));
        chat.read(event("{\"type\":\"message_start\"}"));
        QCOMPARE(chat.stage(), QStringLiteral("thinking"));
        chat.read(block("text"));
        chat.read(words("Found."));
        QCOMPARE(chat.answer(), QStringLiteral("Let me look.\n\nFound."));
        chat.read("not json");
        chat.stop();
    }

    void commands()
    {
        // Asks about one command, notes the reply and says it's done.
        const auto asks = [](const QByteArray &id, const QByteArray &command) {
            return QByteArray("echo '{\"type\":\"control_request\",\"request_id\":\"r") + id + "\",\"request\":{\"subtype\":\"can_use_tool\",\"tool_name\":\"Bash\",\"tool_use_id\":\"" + id
                + "\",\"input\":{\"command\":\"" + command + "\"}}}'\nread -r l; printf '%s\\n' \"$l\" >>$H/asked\n";
        };
        const auto result = [](const QByteArray &id, const QByteArray &text) {
            return QByteArray("echo '{\"type\":\"user\",\"message\":{\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"") + id + "\",\"content\":\"" + text + "\",\"is_error\":false}]}}'\n";
        };
        const QByteArray end = "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"ok\"}'\n";
        claude("read -r l\necho '{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"id\":\"a\",\"name\":\"Bash\",\"input\":{\"command\":\"date\"}}]}}'\n"
               + result("a", "today") + asks("b", "rm x") + result("b", "") + asks("c", "rm y") + result("c", "no") + end
               + "read -r l\n" + asks("d", "rm z") + result("d", "") + end + "sleep 5\n");
        ClaudeChat chat;
        QSignalSpy finished(&chat, &ClaudeChat::finished);
        chat.setTerminal(true);
        chat.ask(QStringLiteral("x"));
        const auto command = [&chat](int at) { return chat.commands().value(at).toMap(); };
        QTRY_COMPARE(chat.stage(), QStringLiteral("asking"));
        QCOMPARE(command(0).value(QStringLiteral("state")).toString(), QStringLiteral("done"));
        QCOMPARE(command(0).value(QStringLiteral("output")).toString(), QStringLiteral("today"));
        QCOMPARE(command(1).value(QStringLiteral("command")).toString(), QStringLiteral("rm x"));
        QCOMPARE(command(1).value(QStringLiteral("state")).toString(), QStringLiteral("asks"));
        // Nothing is said until it's allowed.
        QVERIFY(noted("asked").isEmpty());
        chat.allow(QStringLiteral("other"), true);
        chat.allow(QStringLiteral("b"), true);
        QTRY_COMPARE(command(2).value(QStringLiteral("state")).toString(), QStringLiteral("asks"));
        QVERIFY(noted("asked").contains("\"behavior\":\"allow\""));
        QVERIFY(!noted("asked").contains("deny"));
        chat.allow(QStringLiteral("c"), false);
        QTRY_COMPARE(finished.count(), 1);
        QVERIFY(noted("asked").contains("\"behavior\":\"deny\""));
        QCOMPARE(command(2).value(QStringLiteral("state")).toString(), QStringLiteral("refused"));
        const QList<QByteArray> args = noted("args").split('\n');
        QCOMPARE(args.value(args.indexOf("--tools") + 1), "Bash,WebSearch");
        QCOMPARE(args.value(args.indexOf("--allowedTools") + 1), "WebSearch");
        QCOMPARE(args.value(args.indexOf("--permission-mode") + 1), "manual");
        QVERIFY(args.contains("--restricted"));

        // Trusted: none waits.
        chat.setProperty("trusted", true);
        chat.ask(QStringLiteral("y"));
        QTRY_COMPARE(finished.count(), 2);
        QCOMPARE(noted("asked").count("\"behavior\":\"allow\""), 2);
    }

    void opensAppsWithoutAsking_data()
    {
        QTest::addColumn<QByteArray>("command");
        QTest::addColumn<bool>("runs");
        QTest::newRow("installed") << QByteArray("kstart --application spotify-launcher") << true;
        QTest::newRow("dots") << QByteArray("kstart --application org.kde.dolphin") << true;
        QTest::newRow("not installed") << QByteArray("kstart --application evil") << false;
        QTest::newRow("any command") << QByteArray("kstart rm x") << false;
        QTest::newRow("chained") << QByteArray("kstart --application spotify-launcher; rm x") << false;
        QTest::newRow("another line") << QByteArray("kstart --application spotify-launcher\\nrm x") << false;
        QTest::newRow("ends the line") << QByteArray("kstart --application spotify-launcher\\n") << false;
        QTest::newRow("in it") << QByteArray("kstart --application $(rm x)") << false;
        QTest::newRow("before it") << QByteArray("rm x && kstart --application spotify-launcher") << false;
        QTest::newRow("a file for it") << QByteArray("kstart --application spotify-launcher --url /x") << false;
    }
    void opensAppsWithoutAsking()
    {
        QFETCH(QByteArray, command);
        QFETCH(bool, runs);
        claude("sleep 20\n");
        ClaudeChat chat;
        chat.setTerminal(true);
        chat.setProperty("apps", QVariantList{QVariantMap{{QStringLiteral("key"), QStringLiteral("spotify-launcher.desktop")}, {QStringLiteral("title"), QStringLiteral("Spotify")}},
                                              QVariantMap{{QStringLiteral("key"), QStringLiteral("org.kde.dolphin.desktop")}, {QStringLiteral("title"), QStringLiteral("Dolphin")}}});
        chat.ask(QStringLiteral("x"));
        QTRY_VERIFY(noted("args").contains("Spotify = spotify-launcher\nDolphin = org.kde.dolphin\n"));
        chat.read("{\"type\":\"control_request\",\"request_id\":\"r\",\"request\":{\"subtype\":\"can_use_tool\",\"tool_name\":\"Bash\",\"tool_use_id\":\"t\",\"input\":{\"command\":\"" + command + "\"}}}");
        QCOMPARE(chat.stage() != QStringLiteral("asking"), runs);
        chat.stop();
    }

    void noCommandsWithoutTheTerminal()
    {
        claude("read -r l\necho '{\"type\":\"control_request\",\"request_id\":\"r\",\"request\":{\"subtype\":\"can_use_tool\",\"tool_name\":\"Bash\",\"tool_use_id\":\"t\",\"input\":{\"command\":\"rm x\"}}}'\n"
               "read -r l; printf '%s\\n' \"$l\" >>$H/asked\nsleep 5\n");
        ClaudeChat chat;
        chat.setProperty("trusted", true);
        chat.ask(QStringLiteral("x"));
        QTRY_VERIFY(noted("asked").contains("deny"));
        QVERIFY(!noted("args").contains("Bash"));
        chat.stop();
    }

    void problems_data()
    {
        QTest::addColumn<QByteArray>("body");
        QTest::addColumn<QString>("problem");
        QTest::newRow("signed out") << QByteArray("read -r l\necho '{\"type\":\"assistant\",\"error\":\"authentication_failed\"}'\n"
                                                  "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":true,\"result\":\"Please run /login\"}'\n") << QStringLiteral("signin");
        QTest::newRow("limit") << QByteArray("read -r l\necho '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":true,\"result\":\"Limit reached\"}'\n") << QStringLiteral("Limit reached");
        QTest::newRow("too old") << QByteArray("echo \"error: unknown option\" >&2\nexit 1\n") << QStringLiteral("error: unknown option");
        QTest::newRow("gone") << QByteArray("exit 0\n") << QStringLiteral("Claude Code stopped before answering.");
    }
    void problems()
    {
        QFETCH(QByteArray, body);
        QFETCH(QString, problem);
        claude(body);
        ClaudeChat chat;
        QSignalSpy finished(&chat, &ClaudeChat::finished);
        chat.ask(QStringLiteral("x"));
        QTRY_COMPARE(finished.count(), 1);
        QCOMPARE(finished.at(0).at(0).toString(), problem);
        QVERIFY(!chat.busy());
    }
};

QTEST_GUILESS_MAIN(TestClaudeChat)
#include "tst_claudechat.moc"
