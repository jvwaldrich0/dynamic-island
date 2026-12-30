#include "googleaccount.h"

#include <QCryptographicHash>
#include <QFile>
#include <QJsonDocument>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRandomGenerator>
#include <QTcpServer>
#include <QTcpSocket>
#include <QUrlQuery>
#include <qt6keychain/keychain.h>

// Nothing here may log a URL, a request or an answer: they carry secrets.

namespace
{
constexpr int kTransferTimeoutMs = 30 * 1000;
constexpr int kBrowserTimeoutMs = 5 * 60 * 1000;
constexpr int kMaxRequestLine = 8 * 1024;
constexpr int kMaxPages = 20;
const QString kService = QStringLiteral("waldrich-island");
const QString kKey = QStringLiteral("google-calendar");

QString randomText()
{
    quint32 words[8];
    QRandomGenerator::system()->fillRange(words);
    return QString::fromLatin1(QByteArray(reinterpret_cast<const char *>(words), sizeof(words))
                                   .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
}

QByteArray formEncoded(const QList<QPair<QString, QString>> &form)
{
    QByteArray out;
    for (const auto &[key, value] : form)
        out += (out.isEmpty() ? "" : "&") + QUrl::toPercentEncoding(key) + '=' + QUrl::toPercentEncoding(value);
    return out;
}
}

GoogleAccount::GoogleAccount(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
    , m_tokenUrl(QStringLiteral("https://oauth2.googleapis.com/token"))
    , m_revokeUrl(QStringLiteral("https://oauth2.googleapis.com/revoke"))
    , m_apiUrl(QStringLiteral("https://www.googleapis.com/calendar/v3"))
{
    m_net->setTransferTimeout(kTransferTimeoutMs);
    m_patience.setSingleShot(true);
    m_patience.setInterval(kBrowserTimeoutMs);
    connect(&m_patience, &QTimer::timeout, this, [this] { fail(QStringLiteral("The sign-in took too long. Try again.")); });
}

void GoogleAccount::setServer(const QString &base)
{
    m_tokenUrl = base + QStringLiteral("/token");
    m_revokeUrl = base + QStringLiteral("/revoke");
    m_apiUrl = base;
}

void GoogleAccount::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    m_enabled = enabled;
    Q_EMIT changed();
    if (!enabled || hasClient())
        return;
    const int attempt = m_attempt;
    readStore([this, attempt](const QByteArray &data, const QString &error) {
        if (attempt != m_attempt)
            return;
        const QJsonObject kept = QJsonDocument::fromJson(data).object();
        m_clientId = kept[u"id"].toString();
        m_clientSecret = kept[u"secret"].toString();
        m_refreshToken = kept[u"refresh"].toString();
        m_email = kept[u"email"].toString();
        m_expired = m_refreshToken.isEmpty();
        m_error = error;
        Q_EMIT changed();
    });
}

bool GoogleAccount::readClient(const QUrl &url)
{
    QFile file(url.toLocalFile());
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const QJsonObject client = QJsonDocument::fromJson(file.read(64 * 1024)).object()[u"installed"].toObject();
    const QString id = client[u"client_id"].toString();
    const QString secret = client[u"client_secret"].toString();
    if (id.isEmpty() || secret.isEmpty())
        return false;
    m_clientId = id;
    m_clientSecret = secret;
    return true;
}

void GoogleAccount::signIn(const QUrl &clientFile)
{
    if (m_busy)
        return;
    ++m_attempt;
    if (!clientFile.isEmpty() && !readClient(clientFile)) {
        fail(QStringLiteral("That isn't the file of a Google desktop app."));
        return;
    }
    if (!hasClient())
        return;
    m_error.clear();
    m_busy = true;
    listen();
}

void GoogleAccount::listen()
{
    m_server = new QTcpServer(this);
    if (!m_server->listen(QHostAddress::LocalHost)) {
        fail(QStringLiteral("Couldn't wait for the browser's answer."));
        return;
    }
    connect(m_server, &QTcpServer::newConnection, this, [this] {
        while (auto *socket = m_server ? m_server->nextPendingConnection() : nullptr) {
            connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            connect(socket, &QTcpSocket::readyRead, this, [this, socket] { answerBrowser(socket); });
        }
    });
    m_patience.start();
    m_state = randomText();
    m_verifier = randomText();
    m_redirect = QStringLiteral("http://127.0.0.1:%1").arg(m_server->serverPort());
    const QByteArray challenge = QCryptographicHash::hash(m_verifier.toLatin1(), QCryptographicHash::Sha256)
                                     .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals);
    QUrl url(QStringLiteral("https://accounts.google.com/o/oauth2/v2/auth"));
    url.setQuery(QString::fromLatin1(formEncoded({
        {QStringLiteral("client_id"), m_clientId},
        {QStringLiteral("redirect_uri"), m_redirect},
        {QStringLiteral("response_type"), QStringLiteral("code")},
        {QStringLiteral("scope"), QStringLiteral("https://www.googleapis.com/auth/calendar.readonly")},
        {QStringLiteral("state"), m_state},
        {QStringLiteral("code_challenge"), QString::fromLatin1(challenge)},
        {QStringLiteral("code_challenge_method"), QStringLiteral("S256")},
        // Both are needed for Google to hand out a lasting sign-in every time.
        {QStringLiteral("access_type"), QStringLiteral("offline")},
        {QStringLiteral("prompt"), QStringLiteral("consent")},
    })), QUrl::StrictMode);
    Q_EMIT changed();
    Q_EMIT browserRequested(url);
}

void GoogleAccount::answerBrowser(QTcpSocket *socket)
{
    if (!socket->canReadLine()) {
        if (socket->bytesAvailable() > kMaxRequestLine)
            socket->abort();
        return;
    }
    const QList<QByteArray> request = socket->readLine(kMaxRequestLine).split(' ');
    // Only the first line counts.
    disconnect(socket, &QTcpSocket::readyRead, this, nullptr);
    const QUrlQuery query(QUrl(QString::fromLatin1(request.value(1))).query());
    const QString code = query.queryItemValue(QStringLiteral("code"), QUrl::FullyDecoded);
    // Anything without this sign-in's state is not Google's answer (a favicon, another page).
    const bool ours = m_server && request.value(0) == "GET" && query.queryItemValue(QStringLiteral("state")) == m_state;
    const QByteArray text = !ours ? "Not found" : code.isEmpty() ? "The sign-in was cancelled. You can close this tab." : "Done. You can close this tab and go back to the island.";
    socket->write((ours ? "HTTP/1.1 200 OK" : "HTTP/1.1 404 Not Found") + QByteArray("\r\nContent-Type: text/plain; charset=utf-8\r\nConnection: close\r\nContent-Length: ")
                  + QByteArray::number(text.size()) + "\r\n\r\n" + text);
    socket->disconnectFromHost();
    if (!ours)
        return;
    // The answer still has to go out, so the socket outlives the server that made it.
    socket->setParent(this);
    stopListening();
    if (code.isEmpty())
        fail(query.queryItemValue(QStringLiteral("error")) == u"access_denied" ? QStringLiteral("Google didn't give access.")
                                                                                 : QStringLiteral("Google refused the sign-in."));
    else
        exchange(code);
}

void GoogleAccount::exchange(const QString &code)
{
    const int attempt = m_attempt;
    post(m_tokenUrl, {
        {QStringLiteral("grant_type"), QStringLiteral("authorization_code")},
        {QStringLiteral("code"), code},
        {QStringLiteral("code_verifier"), m_verifier},
        {QStringLiteral("redirect_uri"), m_redirect},
        {QStringLiteral("client_id"), m_clientId},
        {QStringLiteral("client_secret"), m_clientSecret},
    }, [this, attempt](int status, const QJsonObject &answer) {
        if (attempt != m_attempt)
            return;
        const QString refresh = answer[u"refresh_token"].toString();
        if (status != 200 || refresh.isEmpty()) {
            fail(status == 0 ? QStringLiteral("Couldn't reach Google.") : QStringLiteral("Google refused the sign-in."));
            return;
        }
        m_accessToken = answer[u"access_token"].toString();
        m_accessUntil = QDateTime::currentDateTimeUtc().addSecs(answer[u"expires_in"].toInt());
        finishSignIn(refresh);
    });
}

// Signed in only once a calendar really opens: the app may lack the Calendar API.
void GoogleAccount::finishSignIn(const QString &refreshToken)
{
    const int attempt = m_attempt;
    get(QUrl(m_apiUrl + QStringLiteral("/calendars/primary")), [this, attempt, refreshToken](int status, const QJsonObject &answer) {
        if (attempt != m_attempt)
            return;
        if (status != 200) {
            const QString why = answer[u"error"].toObject()[u"message"].toString();
            fail(status == 0 ? QStringLiteral("Couldn't reach Google.") : why.isEmpty() ? QStringLiteral("Google didn't open the calendar.") : why);
            return;
        }
        m_refreshToken = refreshToken;
        m_email = answer[u"id"].toString();
        m_expired = false;
        m_busy = false;
        m_enabled = true;
        save();
        Q_EMIT remembered(true);
        Q_EMIT changed();
    });
}

void GoogleAccount::stopListening()
{
    m_patience.stop();
    if (m_server) {
        m_server->close();
        m_server->deleteLater();
        m_server = nullptr;
    }
}

void GoogleAccount::fail(const QString &message)
{
    stopListening();
    ++m_attempt;
    m_busy = false;
    m_error = message;
    Q_EMIT changed();
}

void GoogleAccount::cancel()
{
    if (m_busy)
        fail(QString());
}

void GoogleAccount::signOut()
{
    if (isSignedIn())
        post(m_revokeUrl, {{QStringLiteral("token"), m_refreshToken}}, [](int, const QJsonObject &) { });
    m_clientId.clear();
    m_clientSecret.clear();
    m_refreshToken.clear();
    m_accessToken.clear();
    m_email.clear();
    m_expired = false;
    m_enabled = false;
    clearStore();
    Q_EMIT remembered(false);
    fail(QString());
}

void GoogleAccount::save()
{
    const QJsonObject kept{
        {QStringLiteral("id"), m_clientId},
        {QStringLiteral("secret"), m_clientSecret},
        {QStringLiteral("refresh"), m_refreshToken},
        {QStringLiteral("email"), m_email},
    };
    writeStore(QJsonDocument(kept).toJson(QJsonDocument::Compact), [this](const QString &error) {
        if (error.isEmpty())
            return;
        m_error = QStringLiteral("Couldn't save the sign-in in the wallet, so it lasts until the island restarts.");
        Q_EMIT changed();
    });
}

void GoogleAccount::answerTo(QNetworkReply *reply, const JsonCallback &done)
{
    connect(reply, &QNetworkReply::finished, this, [reply, done] {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        // A download cut short has a status too, but isn't an answer.
        const bool cut = reply->error() != QNetworkReply::NoError && status < 400;
        done(cut ? 0 : status, QJsonDocument::fromJson(reply->readAll()).object());
    });
}

void GoogleAccount::post(const QString &url, const QList<QPair<QString, QString>> &form, const JsonCallback &done)
{
    QNetworkRequest request{QUrl(url)};
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    answerTo(m_net->post(request, formEncoded(form)), done);
}

void GoogleAccount::get(const QUrl &url, const JsonCallback &done)
{
    QNetworkRequest request(url);
    request.setRawHeader("Authorization", "Bearer " + m_accessToken.toLatin1());
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    answerTo(m_net->get(request), done);
}

void GoogleAccount::withToken(const std::function<void(bool)> &done)
{
    if (!m_accessToken.isEmpty() && QDateTime::currentDateTimeUtc().secsTo(m_accessUntil) > 60) {
        done(true);
        return;
    }
    const int attempt = m_attempt;
    post(m_tokenUrl, {
        {QStringLiteral("grant_type"), QStringLiteral("refresh_token")},
        {QStringLiteral("refresh_token"), m_refreshToken},
        {QStringLiteral("client_id"), m_clientId},
        {QStringLiteral("client_secret"), m_clientSecret},
    }, [this, attempt, done](int status, const QJsonObject &answer) {
        if (attempt != m_attempt) {
            done(false);
            return;
        }
        if (status == 200) {
            m_accessToken = answer[u"access_token"].toString();
            m_accessUntil = QDateTime::currentDateTimeUtc().addSecs(answer[u"expires_in"].toInt());
        } else if (answer[u"error"].toString() == u"invalid_grant") {
            m_refreshToken.clear();
            m_accessToken.clear();
            m_expired = true;
            save();
            Q_EMIT changed();
        }
        done(status == 200);
    });
}

void GoogleAccount::fetchEvents(const QDateTime &from, const QDateTime &to, const EventsCallback &done)
{
    withToken([this, from, to, done](bool ok) {
        if (ok)
            fetchPage(from, to, QString(), kMaxPages, {}, done);
        else
            done(false, {});
    });
}

void GoogleAccount::fetchPage(const QDateTime &from, const QDateTime &to, const QString &page, int pagesLeft, const QJsonArray &sofar, const EventsCallback &done)
{
    QList<QPair<QString, QString>> query{
        {QStringLiteral("singleEvents"), QStringLiteral("true")},
        {QStringLiteral("maxResults"), QStringLiteral("2500")},
        {QStringLiteral("timeMin"), from.toUTC().toString(Qt::ISODate)},
        {QStringLiteral("timeMax"), to.toUTC().toString(Qt::ISODate)},
        {QStringLiteral("fields"), QStringLiteral("nextPageToken,items(id,status,eventType,summary,description,location,start,end,hangoutLink,conferenceData/entryPoints)")},
    };
    if (!page.isEmpty())
        query.append({QStringLiteral("pageToken"), page});
    QUrl url(m_apiUrl + QStringLiteral("/calendars/primary/events"));
    url.setQuery(QString::fromLatin1(formEncoded(query)), QUrl::StrictMode);
    const int attempt = m_attempt;
    get(url, [this, attempt, from, to, pagesLeft, sofar, done](int status, const QJsonObject &answer) {
        if (attempt != m_attempt || status != 200 || !answer[u"items"].isArray()) {
            // The next round asks for a fresh one.
            if (status == 401)
                m_accessToken.clear();
            done(false, {});
            return;
        }
        QJsonArray events = sofar;
        for (const auto &event : answer[u"items"].toArray())
            events.append(event);
        const QString next = answer[u"nextPageToken"].toString();
        if (next.isEmpty() || pagesLeft <= 1)
            done(true, events);
        else
            fetchPage(from, to, next, pagesLeft - 1, events, done);
    });
}

void GoogleAccount::readStore(const std::function<void(const QByteArray &, const QString &)> &done)
{
    auto *job = new QKeychain::ReadPasswordJob(kService, this);
    job->setKey(kKey);
    connect(job, &QKeychain::Job::finished, this, [job, done] {
        const bool fine = job->error() == QKeychain::NoError || job->error() == QKeychain::EntryNotFound;
        done(job->binaryData(), fine ? QString() : QStringLiteral("Couldn't open the wallet with the Google sign-in."));
    });
    job->start();
}

void GoogleAccount::writeStore(const QByteArray &data, const std::function<void(const QString &)> &done)
{
    auto *job = new QKeychain::WritePasswordJob(kService, this);
    job->setKey(kKey);
    job->setBinaryData(data);
    connect(job, &QKeychain::Job::finished, this, [job, done] { done(job->error() == QKeychain::NoError ? QString() : job->errorString()); });
    job->start();
}

void GoogleAccount::clearStore()
{
    auto *job = new QKeychain::DeletePasswordJob(kService, this);
    job->setKey(kKey);
    job->start();
}
