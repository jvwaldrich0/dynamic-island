#include "assistant.h"
#include "claudechat.h"
#include "wallet.h"

#include <QHostAddress>
#include <QJsonArray>
#include <QJsonDocument>
#include <QQmlEngine>
#include <algorithm>
#include <memory>

using namespace Qt::StringLiterals;

namespace
{
// Without a word for this long nobody is there. An Ollama may first have to load its model.
constexpr int kSilenceMs = 5 * 60 * 1000;
constexpr int kMostTokens = 16000;
// Older words of a long conversation stay out.
constexpr int kMostTurns = 40;
constexpr qsizetype kMostError = 300;
}

AssistantReply::AssistantReply(QObject *parent)
    : QObject(parent)
{
    // It isn't for QML to delete while an answer is coming.
    QQmlEngine::setObjectOwnership(this, QQmlEngine::CppOwnership);
    m_drawing.setSingleShot(true);
    m_drawing.setInterval(40);
    connect(&m_drawing, &QTimer::timeout, this, &AssistantReply::textChanged);
}

void AssistantReply::setText(const QString &text)
{
    if (text == m_text)
        return;
    m_text = text;
    setStage(u"writing"_s);
    if (!m_drawing.isActive())
        m_drawing.start();
}

void AssistantReply::setStage(const QString &stage)
{
    if (stage == m_stage)
        return;
    m_stage = stage;
    Q_EMIT stageChanged();
}

void AssistantReply::stop()
{
    if (m_over)
        return;
    m_over = true;
    m_drawing.stop();
    if (m_reply)
        m_reply->abort();
    if (auto *claude = findChild<ClaudeChat *>())
        claude->stop();
    setStage({});
    deleteLater();
}

void AssistantReply::finish(const QString &problem)
{
    if (m_over)
        return;
    m_over = true;
    if (m_drawing.isActive()) {
        m_drawing.stop();
        Q_EMIT textChanged();
    }
    setStage({});
    Q_EMIT finished(problem);
    deleteLater();
}

Assistant::Assistant(QObject *parent)
    : QObject(parent)
{
    m_network.setRedirectPolicy(QNetworkRequest::ManualRedirectPolicy);
    connect(this, &Assistant::changed, this, [this] {
        // Of another provider or address.
        if (m_keyOf != keyName()) {
            m_key.clear();
            m_keyOf.clear();
        }
    });
}

QUrl Assistant::readAddress(const QString &text)
{
    QString typed = text.trimmed();
    if (typed.isEmpty())
        return {};
    if (!typed.contains("://"_L1))
        typed.prepend(isLocal(QUrl(u"http://"_s + typed)) ? "http://"_L1 : "https://"_L1);
    QUrl url(typed, QUrl::StrictMode);
    if (!url.isValid() || url.host().isEmpty() || (url.scheme() != "https"_L1 && url.scheme() != "http"_L1) || !url.userInfo().isEmpty())
        return {};
    url.setQuery(QString());
    url.setFragment(QString());
    QString path = url.path();
    while (path.endsWith(u'/'))
        path.chop(1);
    url.setPath(path);
    return url;
}

bool Assistant::isLocal(const QUrl &url) { return url.host() == "localhost"_L1 || QHostAddress(url.host()).isLoopback(); }

QUrl Assistant::anthropic() const { return QUrl(u"https://api.anthropic.com/v1"_s); }

QUrl Assistant::base() const
{
    if (m_provider == "anthropic"_L1)
        return anthropic();
    QUrl url = readAddress(m_address);
    if (m_provider == "openai"_L1 && !url.isEmpty() && url.path().isEmpty())
        url.setPath(u"/v1"_s);
    return url;
}

AnswerStream::Kind Assistant::kind() const
{
    return m_provider == "anthropic"_L1 ? AnswerStream::Anthropic : m_provider == "openai"_L1 ? AnswerStream::OpenAi : AnswerStream::Ollama;
}

QString Assistant::keyName() const
{
    // By address, so that a key never goes to another one than it was typed for.
    return m_provider == "anthropic"_L1 ? m_provider : m_provider == "openai"_L1 ? base().toString(QUrl::RemovePath) : QString();
}

QString Assistant::addressProblem() const
{
    const QUrl url = base();
    if (url.isEmpty())
        return m_address.trimmed().isEmpty() ? u"Type the provider's address."_s : u"That address can't be used. It should look like https://example.com/v1."_s;
    if (isOnline() && url.scheme() != "https"_L1 && !isLocal(url))
        return u"The address has to start with https://, so that nobody on the way can read the key and what you type."_s;
    return {};
}

QString Assistant::missing() const
{
    if (m_provider == "claude"_L1)
        return ClaudeChat::program().isEmpty() ? u"Claude Code isn't installed."_s : QString();
    if (m_provider != "ollama"_L1 && !isOnline())
        return u"Choose who answers first."_s;
    if (const QString problem = addressProblem(); !problem.isEmpty())
        return problem;
    if (m_provider == "anthropic"_L1 && !hasKey())
        return u"It needs your key for Anthropic's API."_s;
    return m_model.trimmed().isEmpty() ? u"Choose a model."_s : QString();
}

void Assistant::readStore(const QString &name, const std::function<void(const QByteArray &, bool)> &done) { Wallet::read(this, u"assistant "_s + name, done); }
void Assistant::writeStore(const QString &name, const QByteArray &data, const std::function<void(const QString &)> &done) { Wallet::write(this, u"assistant "_s + name, data, done); }
void Assistant::clearStore(const QString &name) { Wallet::clear(this, u"assistant "_s + name); }

void Assistant::withKey(const std::function<void(const QByteArray &, const QString &)> &done)
{
    const QString name = keyName();
    if (!hasKey() || m_keyOf == name) {
        done(hasKey() ? m_key : QByteArray(), {});
        return;
    }
    readStore(name, [this, name, done](const QByteArray &data, bool opened) {
        if (!opened) {
            done({}, u"The wallet with the key couldn't be opened."_s);
        } else if (data.isEmpty()) {
            m_keys.removeAll(name);
            Q_EMIT keysEdited(m_keys);
            Q_EMIT changed();
            done({}, u"The key isn't in the wallet any more. Type it again in the settings."_s);
        } else {
            if (name == keyName()) {
                m_key = data;
                m_keyOf = name;
            }
            done(data, {});
        }
    });
}

void Assistant::setKey(const QString &typed)
{
    const QByteArray key = typed.trimmed().toUtf8();
    const QString name = keyName();
    if (key.isEmpty() || !isOnline())
        return;
    if (const QString problem = addressProblem(); !problem.isEmpty()) {
        Q_EMIT keySaved(problem);
        return;
    }
    // It becomes a line of the request.
    if (std::any_of(key.begin(), key.end(), [](char c) { return c <= ' ' || c > '~'; })) {
        Q_EMIT keySaved(u"That doesn't look like a key: it has spaces or other signs in it."_s);
        return;
    }
    writeStore(name, key, [this, name, key](const QString &problem) {
        if (!problem.isEmpty()) {
            Q_EMIT keySaved(u"The key couldn't be put in the wallet, so it wasn't kept."_s);
            return;
        }
        if (name == keyName()) {
            m_key = key;
            m_keyOf = name;
        }
        if (!m_keys.contains(name))
            m_keys << name;
        Q_EMIT keysEdited(m_keys);
        Q_EMIT changed();
        Q_EMIT keySaved({});
    });
}

void Assistant::forgetKey()
{
    const QString name = keyName();
    if (name.isEmpty())
        return;
    clearStore(name);
    m_key.clear();
    m_keyOf.clear();
    m_keys.removeAll(name);
    Q_EMIT keysEdited(m_keys);
    Q_EMIT changed();
}

QNetworkRequest Assistant::request(const QString &path, const QByteArray &key) const
{
    QUrl url = base();
    url.setPath(url.path() + path);
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setHeader(QNetworkRequest::ContentTypeHeader, u"application/json"_s);
    request.setTransferTimeout(kSilenceMs);
    if (m_provider == "anthropic"_L1)
        request.setRawHeader("anthropic-version", "2026-10-21");
    if (!key.isEmpty() && (url.scheme() == "https"_L1 || isLocal(url)))
        request.setRawHeader(m_provider == "anthropic"_L1 ? "x-api-key" : "Authorization", m_provider == "anthropic"_L1 ? key : "Bearer " + key);
    return request;
}

QString Assistant::problemOf(QNetworkReply *reply, const QByteArray &body, const QByteArray &key, const QUrl &base, const QString &provider)
{
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QString where = base.host() + (base.port() > 0 ? u':' + QString::number(base.port()) : QString());
    if (status == 0) {
        switch (reply->error()) {
        case QNetworkReply::NoError:
            return {};
        case QNetworkReply::ConnectionRefusedError:
            return provider == "ollama"_L1 ? u"Ollama isn't running at %1."_s.arg(where) : u"Nothing answers at %1."_s.arg(where);
        case QNetworkReply::HostNotFoundError:
            return u"There is no %1, or no internet."_s.arg(where);
        case QNetworkReply::SslHandshakeFailedError:
            return u"%1 couldn't prove who it is, so nothing was sent."_s.arg(where);
        case QNetworkReply::OperationCanceledError:
        case QNetworkReply::TimeoutError:
            return u"%1 didn't answer in time."_s.arg(where);
        default:
            return u"The connection to %1 was lost."_s.arg(where);
        }
    }
    if (status >= 300 && status < 400)
        return u"%1 points to another address. Type that one in the settings if you trust it."_s.arg(where);
    // Servers repeat part of a wrong key here.
    if (status == 401)
        return key.isEmpty() ? u"%1 wants a key."_s.arg(where) : u"%1 didn't accept the key."_s.arg(where);
    if (status >= 400) {
        QString said = AnswerStream::errorText(body);
        if (!key.isEmpty())
            said.replace(QString::fromLatin1(key), u"•••"_s);
        said = said.left(kMostError);
        if (status == 429)
            return u"%1 has had enough questions for now."_s.arg(where) + (said.isEmpty() ? QString() : u' ' + said);
        return said.isEmpty() ? u"%1 couldn't answer (error %2)."_s.arg(where).arg(status) : said;
    }
    return reply->error() == QNetworkReply::NoError ? QString() : u"The connection to %1 was lost."_s.arg(where);
}

AssistantReply *Assistant::ask(const QVariantList &turns, const QString &instructions)
{
    auto *answer = new AssistantReply(this);
    // Not before the one who asks has it.
    const auto fail = [answer](const QString &problem) { QTimer::singleShot(0, answer, [answer, problem] { answer->finish(problem); }); };
    if (const QString lacks = m_provider == "claude"_L1 ? u"Choose who answers first."_s : missing(); !lacks.isEmpty()) {
        fail(lacks);
        return answer;
    }

    const QString system = instructions.isEmpty() ? ClaudeChat::talking() : instructions;
    QJsonArray messages;
    if (m_provider != "anthropic"_L1)
        messages << QJsonObject{{u"role"_s, u"system"_s}, {u"content"_s, system}};
    bool begun = false;
    for (qsizetype i = qMax(0, turns.size() - kMostTurns); i < turns.size(); ++i) {
        const QVariantMap turn = turns.at(i).toMap();
        const bool mine = turn.value(u"role"_s).toString() != "assistant"_L1;
        begun = begun || mine;
        if (begun && !turn.value(u"text"_s).toString().trimmed().isEmpty())
            messages << QJsonObject{{u"role"_s, mine ? u"user"_s : u"assistant"_s}, {u"content"_s, turn.value(u"text"_s).toString()}};
    }
    if (messages.isEmpty() || messages.last()["role"_L1].toString() != "user"_L1) {
        fail(u"There is nothing to ask."_s);
        return answer;
    }
    QJsonObject body{{u"model"_s, m_model.trimmed()}, {u"stream"_s, true}, {u"messages"_s, messages}};
    if (m_provider == "anthropic"_L1) {
        body.insert(u"system"_s, system);
        body.insert(u"max_tokens"_s, kMostTokens);
    }

    const QUrl to = base();
    const QString path = m_provider == "anthropic"_L1 ? u"/messages"_s : m_provider == "openai"_L1 ? u"/chat/completions"_s : u"/api/chat"_s;
    const QString provider = m_provider;
    const auto kind = this->kind();
    // Without the key yet: the provider may be another one by the time the wallet is open.
    const QNetworkRequest plain = request(path, {});
    const QByteArray data = QJsonDocument(body).toJson(QJsonDocument::Compact);
    withKey([this, guard = QPointer<AssistantReply>(answer), fail, to, provider, kind, plain, data](const QByteArray &key, const QString &problem) {
        if (!guard || guard->m_over)
            return;
        AssistantReply *answer = guard;
        if (!problem.isEmpty()) {
            fail(problem);
            return;
        }
        QNetworkRequest request = plain;
        // As in request(); missing() has already seen to it that the address is fit for a key.
        if (!key.isEmpty())
            request.setRawHeader(provider == "anthropic"_L1 ? "x-api-key" : "Authorization", provider == "anthropic"_L1 ? key : "Bearer " + key);
        QNetworkReply *reply = m_network.post(request, data);
        // Gone with the answer, at the latest.
        reply->setParent(answer);
        answer->m_reply = reply;
        auto stream = std::make_shared<AnswerStream>(kind);
        const auto fine = [reply] { return reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 200; };
        const auto read = [answer, reply, stream, fine] {
            if (answer->m_over || !fine())
                return;
            stream->feed(reply->readAll());
            answer->setText(stream->text());
        };
        const auto scrubbed = [key](QString said) { return (key.isEmpty() ? said : said.replace(QString::fromLatin1(key), u"•••"_s)).left(kMostError); };
        connect(reply, &QNetworkReply::readyRead, answer, [answer, reply, stream, read, scrubbed] {
            read();
            // Over, whether or not the server hangs up.
            if (stream->complete() || !stream->problem().isEmpty()) {
                answer->finish(scrubbed(stream->problem()));
                reply->abort();
            }
        });
        connect(reply, &QNetworkReply::finished, answer, [answer, reply, stream, read, fine, scrubbed, key, to, provider] {
            if (answer->m_over)
                return;
            read();
            if (!fine()) {
                const QString problem = problemOf(reply, reply->read(64 * 1024), key, to, provider);
                answer->finish(problem.isEmpty() ? u"The server's answer couldn't be read."_s : problem);
                return;
            }
            stream->end();
            answer->setText(stream->text());
            answer->finish(!stream->problem().isEmpty() ? scrubbed(stream->problem())
                               : stream->complete()     ? QString()
                               : stream->text().isEmpty() ? u"The server's answer couldn't be read."_s
                                                          : u"The connection was lost before the answer was finished."_s);
        });
    });
    return answer;
}

AssistantReply *Assistant::once(const QString &text, const QString &instructions)
{
    if (m_provider != "claude"_L1)
        return ask({QVariantMap{{u"role"_s, u"user"_s}, {u"text"_s, text}}}, instructions);
    auto *answer = new AssistantReply(this);
    auto *claude = new ClaudeChat(answer);
    claude->setProperty("talksOnly", true);
    claude->setProperty("instructions", instructions);
    connect(claude, &ClaudeChat::answerChanged, answer, [answer, claude] { answer->setText(claude->answer()); });
    connect(claude, &ClaudeChat::finished, answer, [answer, claude](const QString &problem) {
        answer->setText(claude->answer());
        answer->finish(problem == "signin"_L1 ? u"Claude Code isn't signed in."_s : problem);
    });
    QTimer::singleShot(0, claude, [this, answer, claude, text] {
        if (const QString lacks = claude->available() ? QString() : u"Claude Code isn't installed."_s; !lacks.isEmpty() || text.trimmed().isEmpty())
            answer->finish(lacks.isEmpty() ? u"There is nothing to ask."_s : lacks);
        else if (!answer->m_over)
            claude->ask(text);
    });
    return answer;
}

void Assistant::lookForModels()
{
    // Only the last one asked for counts.
    const int look = ++m_look;
    if (m_looking)
        m_looking->abort();
    m_looking = nullptr;
    m_models.clear();
    m_modelsProblem = m_provider == "ollama"_L1 || isOnline() ? addressProblem() : QString();
    if (m_modelsProblem.isEmpty() && m_provider == "anthropic"_L1 && !hasKey())
        m_modelsProblem = u"It needs your key first."_s;
    Q_EMIT modelsChanged();
    if (!m_modelsProblem.isEmpty() || (m_provider != "ollama"_L1 && !isOnline()))
        return;
    withKey([this, look](const QByteArray &key, const QString &problem) {
        if (look != m_look)
            return;
        if (!problem.isEmpty()) {
            m_modelsProblem = problem;
            Q_EMIT modelsChanged();
            return;
        }
        QNetworkRequest request = this->request(m_provider == "ollama"_L1 ? u"/api/tags"_s : u"/models"_s, key);
        if (m_provider == "anthropic"_L1) {
            QUrl url = request.url();
            url.setQuery(u"limit=1000"_s);
            request.setUrl(url);
        }
        request.setTransferTimeout(20 * 1000);
        QNetworkReply *reply = m_network.get(request);
        m_looking = reply;
        Q_EMIT modelsChanged();
        connect(reply, &QNetworkReply::finished, this, [this, reply, look, key, to = base(), provider = m_provider] {
            reply->deleteLater();
            if (look != m_look)
                return;
            m_looking = nullptr;
            const QByteArray body = reply->read(8 * 1000 * 1000);
            m_modelsProblem = problemOf(reply, body, key, to, provider);
            const QJsonObject said = QJsonDocument::fromJson(body).object();
            const bool ollama = provider == "ollama"_L1;
            if (m_modelsProblem.isEmpty())
                for (const QJsonValue &model : said[ollama ? "models"_L1 : "data"_L1].toArray())
                    if (const QString name = model[ollama ? "name"_L1 : "id"_L1].toString(); !name.isEmpty())
                        m_models << name;
            if (m_modelsProblem.isEmpty() && m_models.isEmpty())
                m_modelsProblem = ollama ? u"This Ollama has no models yet. Get one with \"ollama pull\" in a terminal."_s : u"It didn't tell which models it has. Type the name of one."_s;
            Q_EMIT modelsChanged();
        });
    });
}
