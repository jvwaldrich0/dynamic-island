#pragma once

#include <QDateTime>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <functional>
#include <qqmlintegration.h>

class QNetworkAccessManager;
class QNetworkReply;
class QTcpServer;
class QTcpSocket;

// One Google account, signed in through the browser, that may only read calendars. The app's id and
// secret come from the user's own Google Cloud client file; they and the sign-in live in the wallet.
class GoogleAccount : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Off, the wallet is never opened: only who signed in once pays for unlocking it.
    Q_PROPERTY(bool enabled READ isEnabled WRITE setEnabled NOTIFY changed)
    Q_PROPERTY(bool hasClient READ hasClient NOTIFY changed)
    Q_PROPERTY(bool signedIn READ isSignedIn NOTIFY changed)
    // It was signed in, and Google no longer accepts it (expired or revoked).
    Q_PROPERTY(bool needsSignIn READ needsSignIn NOTIFY changed)
    // Waiting for the browser, or for Google's answer.
    Q_PROPERTY(bool busy READ isBusy NOTIFY changed)
    Q_PROPERTY(QString email READ email NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    using EventsCallback = std::function<void(bool ok, const QJsonArray &events)>;

    explicit GoogleAccount(QObject *parent = nullptr);

    bool isEnabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    bool hasClient() const { return !m_clientId.isEmpty(); }
    bool isSignedIn() const { return !m_refreshToken.isEmpty(); }
    bool needsSignIn() const { return m_expired; }
    bool isBusy() const { return m_busy; }
    QString email() const { return m_email; }
    QString error() const { return m_error; }

    // clientFile is the JSON Google Cloud gives for a desktop app; empty uses the one kept before.
    Q_INVOKABLE void signIn(const QUrl &clientFile = QUrl());
    Q_INVOKABLE void cancel();
    // Forgets everything, the client too, and takes the access back at Google.
    Q_INVOKABLE void signOut();

    // The main calendar's events, repeated ones already spelled out.
    void fetchEvents(const QDateTime &from, const QDateTime &to, const EventsCallback &done);

    // For the tests: a made-up Google.
    void setServer(const QString &base);

Q_SIGNALS:
    void changed();
    void browserRequested(const QUrl &url);
    // Something is kept in the wallet from now on (or no longer), to set `enabled` at the next start.
    void remembered(bool on);

protected:
    // The wallet; the tests keep it in memory instead.
    virtual void readStore(const std::function<void(const QByteArray &data, const QString &error)> &done);
    virtual void writeStore(const QByteArray &data, const std::function<void(const QString &error)> &done);
    virtual void clearStore();

private:
    using JsonCallback = std::function<void(int status, const QJsonObject &answer)>;
    void answerTo(QNetworkReply *reply, const JsonCallback &done);
    void post(const QString &url, const QList<QPair<QString, QString>> &form, const JsonCallback &done);
    void get(const QUrl &url, const JsonCallback &done);
    void withToken(const std::function<void(bool ok)> &done);
    void fetchPage(const QDateTime &from, const QDateTime &to, const QString &page, int pagesLeft, const QJsonArray &sofar, const EventsCallback &done);
    bool readClient(const QUrl &file);
    void listen();
    void answerBrowser(QTcpSocket *socket);
    void exchange(const QString &code);
    void finishSignIn(const QString &refreshToken);
    void stopListening();
    void fail(const QString &message);
    void save();

    QNetworkAccessManager *m_net;
    QTcpServer *m_server = nullptr;
    QTimer m_patience;
    QString m_tokenUrl;
    QString m_revokeUrl;
    QString m_apiUrl;
    QString m_clientId;
    QString m_clientSecret;
    QString m_refreshToken;
    QString m_accessToken;
    QDateTime m_accessUntil;
    QString m_email;
    QString m_error;
    QString m_state;
    QString m_verifier;
    QString m_redirect;
    bool m_enabled = false;
    bool m_expired = false;
    bool m_busy = false;
    // Bumped by every sign-in, cancel and sign-out, so an answer to an earlier one is dropped.
    int m_attempt = 0;
};
