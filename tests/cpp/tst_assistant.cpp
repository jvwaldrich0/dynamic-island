#include "answerstream.h"
#include "assistant.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

namespace
{
const QByteArray kKey = "sk-made-up-0123456789abcdef";
QStringList logged;
void note(QtMsgType, const QMessageLogContext &, const QString &text) { logged << text; }

const QByteArray kClaude = "event: message_start\ndata: {\"type\":\"message_start\",\"message\":{\"model\":\"made-up-1\",\"content\":[]}}\n\n"
                           "event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"thinking\",\"thinking\":\"\"}}\n\n"
                           "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"hidden\"}}\n\n"
                           "event: ping\ndata: {\"type\": \"ping\"}\n\n"
                           "event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":1,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}\n\n"
                           "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"text_delta\",\"text\":\"Olá, \"}}\n\n"
                           "event: new_kind\ndata: {\"type\":\"new_kind\",\"text\":\"what\"}\n\n"
                           "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"text_delta\",\"text\":\"você 🌍\"}}\n\n"
                           "event: message_delta\ndata: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\"}}\n\n"
                           "event: message_stop\ndata: {\"type\":\"message_stop\"}\n\n";
const QByteArray kOpenAi = ": keep-alive\r\n\r\ndata: {\"model\":\"made-up-1\",\"choices\":[{\"delta\":{\"role\":\"assistant\",\"content\":\"\"},\"finish_reason\":null}]}\r\n\r\n"
                           "data: {\"choices\":[{\"delta\":{\"reasoning_content\":\"hidden\"}}]}\r\n\r\n"
                           "data: {\"choices\":[{\"delta\":{\"content\":\"Olá, \"}}]}\r\n\r\ndata: {\"choices\":[{\"delta\":{\"content\":\"você 🌍\"}}]}\r\n\r\n"
                           "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\r\n\r\ndata: {\"choices\":[],\"usage\":{}}\r\n\r\ndata: [DONE]\r\n\r\n";
const QByteArray kOllama = "{\"model\":\"made-up-1\",\"message\":{\"role\":\"assistant\",\"content\":\"\",\"thinking\":\"hidden\"},\"done\":false}\n"
                           "{\"model\":\"made-up-1\",\"message\":{\"role\":\"assistant\",\"content\":\"Olá, \"},\"done\":false}\n"
                           "{\"model\":\"made-up-1\",\"message\":{\"role\":\"assistant\",\"content\":\"você 🌍\"},\"done\":false}\n"
                           "{\"model\":\"made-up-1\",\"message\":{\"role\":\"assistant\",\"content\":\"\"},\"done\":true,\"done_reason\":\"stop\"}\n";
}

// Answers every request with the same bytes, a few at a time, and notes what it got.
class Server : public QTcpServer
{
public:
    QByteArray body;
    QByteArray status = "200 OK";
    QByteArray headers;
    // Hangs up without the end of the answer.
    bool breaks = false;
    // Says nothing more after the body.
    bool hangs = false;
    int piece = 7;
    QList<QByteArray> got;
    int left = 0;

    Server()
    {
        listen(QHostAddress::LocalHost);
        connect(this, &QTcpServer::newConnection, this, [this] {
            QTcpSocket *socket = nextPendingConnection();
            connect(socket, &QTcpSocket::disconnected, this, [this, socket] { ++left; socket->deleteLater(); });
            auto request = std::make_shared<QByteArray>();
            connect(socket, &QTcpSocket::readyRead, this, [this, socket, request] {
                *request += socket->readAll();
                const auto at = request->indexOf("\r\n\r\n");
                if (at < 0)
                    return;
                const auto length = request->toLower().indexOf("content-length: ");
                const int wanted = length < 0 || length > at ? 0 : request->mid(length + 16, request->indexOf("\r\n", length) - length - 16).toInt();
                if (request->size() < at + 4 + wanted)
                    return;
                got << std::exchange(*request, {});
                socket->write("HTTP/1.1 " + status + "\r\n" + headers + (breaks || hangs ? "Content-Length: 99999" : "Content-Length: " + QByteArray::number(body.size())) + "\r\n\r\n");
                send(socket, 0);
            });
        });
    }
    void send(QTcpSocket *socket, qsizetype from)
    {
        socket->write(body.mid(from, piece));
        socket->flush();
        if (from + piece < body.size())
            QTimer::singleShot(1, socket, [=, this] { send(socket, from + piece); });
        else if (breaks)
            QTimer::singleShot(5, socket, [socket] { socket->disconnectFromHost(); });
    }
    QString at(const QString &path = {}) const { return u"http://127.0.0.1:%1"_s.arg(serverPort()) + path; }
    QJsonObject asked(int i = 0) const { return QJsonDocument::fromJson(got.at(i).mid(got.at(i).indexOf("\r\n\r\n") + 4)).object(); }
};

class Tested : public Assistant
{
public:
    QHash<QString, QByteArray> store;
    QUrl anthropicAt;
    int reads = 0;
    bool opens = true;
    bool keeps = true;

protected:
    void readStore(const QString &name, const std::function<void(const QByteArray &, bool)> &done) override
    {
        ++reads;
        // As the wallet: not at once.
        QTimer::singleShot(0, this, [this, name, done] { done(opens ? store.value(name) : QByteArray(), opens); });
    }
    void writeStore(const QString &name, const QByteArray &data, const std::function<void(const QString &)> &done) override
    {
        if (keeps)
            store[name] = data;
        done(keeps ? QString() : u"no: "_s + QString::fromUtf8(data));
    }
    void clearStore(const QString &name) override { store.remove(name); }
    QUrl anthropic() const override { return anthropicAt; }
};

class TestAssistant : public QObject
{
    Q_OBJECT

    struct Answer {
        QString text;
        QString problem;
        bool came = false;
    };
    static Answer wait(AssistantReply *reply)
    {
        Answer answer;
        QObject::connect(reply, &AssistantReply::finished, reply, [&answer, reply](const QString &problem) { answer = {reply->text(), problem, true}; });
        // A lambda, as QTRY_VERIFY only goes in a void function.
        [&] { QTRY_VERIFY_WITH_TIMEOUT(answer.came, 5000); }();
        return answer;
    }
    static QVariantList question(const QString &text) { return {QVariantMap{{u"role"_s, u"user"_s}, {u"text"_s, text}}}; }
    static void set(Tested &a, const Server &server, const QString &provider, bool key = true)
    {
        a.anthropicAt = QUrl(server.at(u"/v1"_s));
        a.setProperty("provider", provider);
        a.setProperty("address", provider == "anthropic"_L1 ? QString() : server.at());
        a.setProperty("model", u"made-up-1"_s);
        if (key && provider != "ollama"_L1)
            a.setKey(QString::fromLatin1(kKey));
    }

private Q_SLOTS:
    void init()
    {
        logged.clear();
        qInstallMessageHandler(note);
    }
    // Whatever happened, no key in the log.
    void cleanup()
    {
        qInstallMessageHandler(nullptr);
        QVERIFY2(!logged.join(u'\n').contains("sk-made"_L1), qPrintable(logged.join(u'\n')));
    }

    void stream_data()
    {
        QTest::addColumn<int>("kind");
        QTest::addColumn<QByteArray>("bytes");
        QTest::newRow("anthropic") << int(AnswerStream::Anthropic) << kClaude;
        QTest::newRow("openai") << int(AnswerStream::OpenAi) << kOpenAi;
        QTest::newRow("ollama") << int(AnswerStream::Ollama) << kOllama;
    }
    // Cut anywhere, in the middle of a letter too.
    void stream()
    {
        QFETCH(int, kind);
        QFETCH(QByteArray, bytes);
        for (int size = 1; size < 40; ++size) {
            AnswerStream s{AnswerStream::Kind(kind)};
            for (qsizetype at = 0; at < bytes.size(); at += size)
                s.feed(bytes.mid(at, size));
            s.end();
            QCOMPARE(s.text(), u"Olá, você 🌍"_s);
            QCOMPARE(s.model(), u"made-up-1"_s);
            QVERIFY(s.complete() && s.problem().isEmpty());
        }
        AnswerStream half{AnswerStream::Kind(kind)};
        half.feed(bytes.left(bytes.indexOf("voc")));
        half.end();
        QCOMPARE(half.text(), u"Olá, "_s);
        QVERIFY(!half.complete());
    }
    void streamProblems()
    {
        AnswerStream busy(AnswerStream::Anthropic);
        busy.feed("event: error\ndata: {\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}\n\n");
        QCOMPARE(busy.problem(), u"Overloaded"_s);
        AnswerStream no(AnswerStream::Anthropic);
        no.feed("data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"refusal\"}}\n\ndata: {\"type\":\"message_stop\"}\n\n");
        QVERIFY(no.problem().contains("declined"_L1));
        AnswerStream cut(AnswerStream::OpenAi);
        cut.feed("data: {\"choices\":[{\"delta\":{\"content\":\"a\"},\"finish_reason\":\"length\"}]}\n\n");
        QVERIFY(cut.problem().contains("cut off"_L1));
        AnswerStream gone(AnswerStream::Ollama);
        gone.feed("{\"error\":\"an error was encountered while running the model\"}\n");
        QCOMPARE(gone.problem(), u"an error was encountered while running the model"_s);
        for (const auto kind : {AnswerStream::Anthropic, AnswerStream::OpenAi, AnswerStream::Ollama}) {
            AnswerStream junk(kind);
            junk.feed("<html>\n\ndata: nonsense\n\n[1]\nnull\n");
            junk.end();
            QVERIFY(junk.text().isEmpty() && !junk.complete());
        }
    }

    void answers_data()
    {
        QTest::addColumn<QString>("provider");
        QTest::addColumn<QByteArray>("body");
        QTest::addColumn<QByteArray>("path");
        QTest::newRow("anthropic") << u"anthropic"_s << kClaude << QByteArray("POST /v1/messages HTTP");
        QTest::newRow("openai") << u"openai"_s << kOpenAi << QByteArray("POST /v1/chat/completions HTTP");
        QTest::newRow("ollama") << u"ollama"_s << kOllama << QByteArray("POST /api/chat HTTP");
    }
    void answers()
    {
        QFETCH(QString, provider);
        QFETCH(QByteArray, body);
        QFETCH(QByteArray, path);
        Server server;
        server.body = body;
        Tested a;
        set(a, server, provider);
        QCOMPARE(a.missing(), QString());
        AssistantReply *reply = a.ask({QVariantMap{{u"role"_s, u"user"_s}, {u"text"_s, u"Oi"_s}}, QVariantMap{{u"role"_s, u"assistant"_s}, {u"text"_s, u"Olá"_s}},
                                       QVariantMap{{u"role"_s, u"user"_s}, {u"text"_s, u"Tudo bem?"_s}}});
        QCOMPARE(reply->stage(), u"thinking"_s);
        QSignalSpy grows(reply, &AssistantReply::textChanged);
        const Answer answer = wait(reply);
        QCOMPARE(answer.problem, QString());
        QCOMPARE(answer.text, u"Olá, você 🌍"_s);
        QVERIFY(grows.count() >= 1);
        QCOMPARE(server.got.size(), 1);
        QVERIFY2(server.got[0].startsWith(path), server.got[0].constData());
        const QByteArray sent = server.got[0];
        QCOMPARE(sent.toLower().contains("\r\nx-api-key: " + kKey + "\r\n"), provider == "anthropic"_L1);
        QCOMPARE(sent.toLower().contains("\r\nauthorization: bearer " + kKey + "\r\n"), provider == "openai"_L1);
        QCOMPARE(sent.toLower().contains("\r\nanthropic-version: 2026-10-21\r\n"), provider == "anthropic"_L1);
        const QJsonObject asked = server.asked();
        QVERIFY(asked["stream"_L1].toBool());
        QCOMPARE(asked["model"_L1].toString(), u"made-up-1"_s);
        QVERIFY(!asked.contains("tools"_L1));
        QStringList roles;
        for (const auto &m : asked["messages"_L1].toArray())
            roles << m["role"_L1].toString();
        QCOMPARE(roles, provider == "anthropic"_L1 ? QStringList({u"user"_s, u"assistant"_s, u"user"_s}) : QStringList({u"system"_s, u"user"_s, u"assistant"_s, u"user"_s}));
        QCOMPARE(asked.contains("system"_L1) && asked["max_tokens"_L1].toInt() > 0, provider == "anthropic"_L1);
    }

    void stopInTheMiddle_data() { answers_data(); }
    void stopInTheMiddle()
    {
        QFETCH(QString, provider);
        QFETCH(QByteArray, body);
        Server server;
        server.body = body.left(body.indexOf("você"));
        server.hangs = true;
        Tested a;
        set(a, server, provider);
        QPointer<AssistantReply> reply = a.ask(question(u"Oi"_s));
        QSignalSpy finished(reply, &AssistantReply::finished);
        QTRY_COMPARE(reply->text(), u"Olá, "_s);
        reply->stop();
        // The server is told, and nothing more comes.
        QTRY_COMPARE(server.left, 1);
        QTRY_VERIFY(!reply);
        QCOMPARE(finished.count(), 0);
    }
    void serverGoesAway_data() { answers_data(); }
    void serverGoesAway()
    {
        QFETCH(QString, provider);
        QFETCH(QByteArray, body);
        Server server;
        server.body = body.left(body.indexOf("você"));
        server.breaks = true;
        Tested a;
        set(a, server, provider);
        const Answer answer = wait(a.ask(question(u"Oi"_s)));
        QCOMPARE(answer.text, u"Olá, "_s);
        QVERIFY2(answer.problem.contains("lost"_L1), qPrintable(answer.problem));
        // Not there at all.
        server.close();
        const Answer none = wait(a.ask(question(u"Oi"_s)));
        QVERIFY2(none.problem.contains(provider == "ollama"_L1 ? "Ollama isn't running at 127.0.0.1"_L1 : "Nothing answers at"_L1), qPrintable(none.problem));
    }
    void errors()
    {
        Server server;
        Tested a;
        for (const auto &provider : {u"anthropic"_s, u"openai"_s}) {
            set(a, server, provider);
            server.status = "401 Unauthorized";
            server.body = "{\"error\":{\"message\":\"Incorrect API key provided: " + kKey + "\"}}";
            const QString wrong = wait(a.ask(question(u"Oi"_s))).problem;
            QVERIFY2(wrong.contains("didn't accept the key"_L1) && !wrong.contains("sk-"_L1), qPrintable(wrong));
            server.status = "400 Bad Request";
            const QString other = wait(a.ask(question(u"Oi"_s))).problem;
            QVERIFY2(other.contains(u"Incorrect API key provided: \u2022\u2022\u2022"_s), qPrintable(other));
            // In the middle of an answer too.
            server.status = "200 OK";
            server.body = "data: {\"error\":{\"message\":\"bad " + kKey + "\"}}\n\n";
            QCOMPARE(wait(a.ask(question(u"Oi"_s))).problem, u"bad •••"_s);
        }
        set(a, server, u"ollama"_s);
        server.status = "404 Not Found";
        server.body = "{\"error\":\"model 'made-up-1' not found\"}";
        QCOMPARE(wait(a.ask(question(u"Oi"_s))).problem, u"model 'made-up-1' not found"_s);
        server.status = "500 Oh";
        server.body = "<html>";
        QVERIFY(wait(a.ask(question(u"Oi"_s))).problem.contains("error 500"_L1));
        server.status = "200 OK";
        QVERIFY(wait(a.ask(question(u"Oi"_s))).problem.contains("couldn't be read"_L1));
    }
    void redirectsAreNotFollowed()
    {
        Server other, server;
        server.status = "307 Temporary Redirect";
        server.headers = "Location: " + other.at(u"/v1/messages"_s).toUtf8() + "\r\n";
        Tested a;
        for (const auto &provider : {u"anthropic"_s, u"openai"_s, u"ollama"_s}) {
            set(a, server, provider);
            QVERIFY(wait(a.ask(question(u"Oi"_s))).problem.contains("points to another address"_L1));
            a.lookForModels();
            QTRY_VERIFY(!a.lookingForModels() && a.modelsProblem().contains("points to another address"_L1));
        }
        QCOMPARE(other.got.size(), 0);
    }

    void addresses()
    {
        const auto read = [](const char *text) { return Assistant::readAddress(QString::fromLatin1(text)).toString(); };
        QCOMPARE(read("localhost:11434"), u"http://localhost:11434"_s);
        QCOMPARE(read(" https://api.example.com/v1/ "), u"https://api.example.com/v1"_s);
        QCOMPARE(read("api.example.com/v1?key=1#x"), u"https://api.example.com/v1"_s);
        for (const char *bad : {"", "file:///etc/passwd", "https://me:secret@example.com", "https://", "ftp://example.com", "http://a b"})
            QCOMPARE(read(bad), QString());
        for (const char *here : {"http://localhost", "http://127.0.0.1:80", "http://127.9.0.1", "http://[::1]:8080"})
            QVERIFY(Assistant::isLocal(QUrl(QString::fromLatin1(here))));
        for (const char *there : {"http://localhost.example.com", "http://127.0.0.1.example.com", "http://192.168.0.2", "http://example.com"})
            QVERIFY(!Assistant::isLocal(QUrl(QString::fromLatin1(there))));
    }
    // Neither kept nor sent.
    void noKeyWithoutEncryption()
    {
        Tested a;
        a.setProperty("provider", u"openai"_s);
        a.setProperty("model", u"m"_s);
        a.setProperty("address", u"http://192.0.2.1/v1"_s);
        QSignalSpy saved(&a, &Assistant::keySaved);
        a.setKey(QString::fromLatin1(kKey));
        QVERIFY(saved.value(0).value(0).toString().contains("https://"_L1));
        QVERIFY(a.store.isEmpty() && !a.hasKey());
        QVERIFY(wait(a.ask(question(u"Oi"_s))).problem.contains("https://"_L1));
    }
    void aKeyStaysWithItsAddress()
    {
        Server first, second;
        first.body = second.body = kOpenAi;
        Tested a;
        set(a, first, u"openai"_s);
        QVERIFY(a.hasKey());
        QCOMPARE(a.store.size(), 1);
        wait(a.ask(question(u"Oi"_s)));
        QVERIFY(first.got[0].contains(kKey));
        a.setProperty("address", second.at());
        QVERIFY(!a.hasKey());
        wait(a.ask(question(u"Oi"_s)));
        QCOMPARE(second.got.size(), 1);
        QVERIFY(!second.got[0].contains(kKey));
        QVERIFY(!second.got[0].toLower().contains("authorization"));
        // Back again it's there, and gone once forgotten.
        a.setProperty("address", first.at());
        QVERIFY(a.hasKey());
        a.forgetKey();
        QVERIFY(!a.hasKey() && a.store.isEmpty());
    }
    void theWallet()
    {
        Server server;
        server.body = kClaude;
        Tested a;
        set(a, server, u"anthropic"_s, false);
        QVERIFY(a.missing().contains("key"_L1));
        QCOMPARE(a.reads, 0);
        // Known from the settings, it's read when something is asked and not before, and once.
        a.store[u"anthropic"_s] = kKey;
        a.setProperty("keys", QStringList{u"anthropic"_s});
        QCOMPARE(a.missing(), QString());
        QCOMPARE(a.reads, 0);
        QCOMPARE(wait(a.ask(question(u"Oi"_s))).problem, QString());
        wait(a.ask(question(u"Oi"_s)));
        QCOMPARE(a.reads, 1);

        Tested shut;
        set(shut, server, u"anthropic"_s, false);
        shut.setProperty("keys", QStringList{u"anthropic"_s});
        shut.opens = false;
        QVERIFY(wait(shut.ask(question(u"Oi"_s))).problem.contains("couldn't be opened"_L1));
        QVERIFY(shut.hasKey());
        // Taken out by someone else.
        shut.opens = true;
        QSignalSpy edited(&shut, &Assistant::keysEdited);
        QVERIFY(wait(shut.ask(question(u"Oi"_s))).problem.contains("any more"_L1));
        QCOMPARE(edited.count(), 1);
        QVERIFY(!shut.hasKey());

        QSignalSpy saved(&shut, &Assistant::keySaved);
        shut.keeps = false;
        shut.setKey(QString::fromLatin1(kKey));
        QVERIFY(!saved.value(0).value(0).toString().isEmpty() && !saved.value(0).value(0).toString().contains("sk-"_L1));
        QVERIFY(!shut.hasKey());
        shut.keeps = true;
        shut.setKey(u"a key\nX-Other: 1"_s);
        QVERIFY(!shut.hasKey() && shut.store.isEmpty());
        // Stopped while the wallet asks for its password: nothing goes out.
        const auto before = server.got.size();
        Tested slow;
        set(slow, server, u"anthropic"_s, false);
        slow.store[u"anthropic"_s] = kKey;
        slow.setProperty("keys", QStringList{u"anthropic"_s});
        slow.ask(question(u"Oi"_s))->stop();
        QTest::qWait(100);
        QCOMPARE(server.got.size(), before);
    }
    void models()
    {
        Server server;
        Tested a;
        set(a, server, u"ollama"_s);
        server.body = "{\"models\":[{\"name\":\"small:latest\"},{\"name\":\"big:7b\"}]}";
        a.lookForModels();
        QVERIFY(a.lookingForModels());
        QTRY_COMPARE(a.models(), QStringList({u"small:latest"_s, u"big:7b"_s}));
        QVERIFY(server.got.last().startsWith("GET /api/tags HTTP"));
        server.body = "{\"models\":[]}";
        a.lookForModels();
        QTRY_VERIFY(a.modelsProblem().contains("no models yet"_L1));
        server.body = "{\"data\":[{\"id\":\"made-up-1\"}],\"has_more\":false}";
        set(a, server, u"anthropic"_s);
        a.lookForModels();
        QTRY_COMPARE(a.models(), QStringList{u"made-up-1"_s});
        QVERIFY(server.got.last().startsWith("GET /v1/models?limit=1000 HTTP"));
        set(a, server, u"openai"_s);
        a.lookForModels();
        QTRY_COMPARE(a.models(), QStringList{u"made-up-1"_s});
        QVERIFY(server.got.last().startsWith("GET /v1/models HTTP"));
        server.close();
        set(a, server, u"ollama"_s);
        a.lookForModels();
        QTRY_VERIFY(a.modelsProblem().contains("isn't running"_L1));
    }
    // What the translator will use.
    void onceForAnyProvider()
    {
        Server server;
        server.body = kOllama;
        Tested a;
        set(a, server, u"ollama"_s);
        QCOMPARE(wait(a.once(u"Hello, you"_s, u"Translate."_s)).text, u"Olá, você 🌍"_s);
        QCOMPARE(server.asked()["messages"_L1][0]["content"_L1].toString(), u"Translate."_s);
        QCOMPARE(server.asked()["messages"_L1][1]["content"_L1].toString(), u"Hello, you"_s);

        // A made-up Claude Code, that notes how it was started.
        QTemporaryDir home;
        QFile file(home.filePath(u"claude"_s));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("#!/bin/sh\nprintf '[%s]' \"$@\" > '" + home.path().toUtf8() + "/args'\nread q\nprintf '%s' \"$q\" > '" + home.path().toUtf8() + "/asked'\n"
                   "echo '{\"type\":\"result\",\"subtype\":\"success\",\"result\":\"Olá\"}'\nread more\n");
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        file.close();
        const QByteArray path = qgetenv("PATH");
        qputenv("PATH", home.path().toUtf8() + ":" + path);
        a.setProperty("provider", u"claude"_s);
        QCOMPARE(a.missing(), QString());
        const Answer answer = wait(a.once(u"Hello secret"_s, u"Translate."_s));
        qputenv("PATH", path);
        QCOMPARE(answer.problem, QString());
        QCOMPARE(answer.text, u"Olá"_s);
        const auto noted = [&home](const char *name) {
            QFile f(home.filePath(QString::fromLatin1(name)));
            return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
        };
        const QByteArray args = noted("args");
        QVERIFY2(args.contains("[--tools][]") && args.contains("[--system-prompt][Translate.]"), args.constData());
        QVERIFY(!args.contains("Bash") && !args.contains("WebSearch") && !args.contains("secret"));
        QVERIFY(noted("asked").contains("Hello secret"));
    }
    void nothingChosenNothingSent()
    {
        Tested a;
        const Answer answer = wait(a.ask(question(u"Oi"_s)));
        QVERIFY(answer.problem.contains("Choose who answers"_L1));
        a.lookForModels();
        QVERIFY(!a.lookingForModels() && a.models().isEmpty());
        QCOMPARE(a.reads, 0);
        a.setProperty("provider", u"nonsense"_s);
        QVERIFY(!a.missing().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestAssistant)
#include "tst_assistant.moc"
