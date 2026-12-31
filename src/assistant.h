#pragma once

#include "answerstream.h"

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include <functional>
#include <qqmlintegration.h>

class ClaudeChat;

// One answer from Assistant, on its way. It's gone once finished() has been told.
class AssistantReply : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("From Assistant.")

    // "thinking", then "writing"; "" once it's over.
    Q_PROPERTY(QString stage READ stage NOTIFY stageChanged)
    // So far, as Markdown.
    Q_PROPERTY(QString text READ text NOTIFY textChanged)

public:
    QString stage() const { return m_stage; }
    QString text() const { return m_text; }
    // Gives up on it; finished() doesn't come.
    Q_INVOKABLE void stop();

Q_SIGNALS:
    void stageChanged();
    void textChanged();
    // problem is "" when it went well, else what to tell the user.
    void finished(const QString &problem);

private:
    friend class Assistant;
    explicit AssistantReply(QObject *parent);
    void setText(const QString &text);
    void setStage(const QString &stage);
    void finish(const QString &problem);

    QPointer<QNetworkReply> m_reply;
    // Words come faster than they're worth drawing.
    QTimer m_drawing;
    QString m_stage = QStringLiteral("thinking");
    QString m_text;
    bool m_over = false;
};

// Questions to the provider the user chose: the Claude Code installed here, an Ollama, Anthropic's API or
// an address that speaks as OpenAI's does. It only talks: no provider gets tools. Nothing is looked up,
// started or sent until something is asked.
//
// The key of an online one is only in the wallet. It goes over https or to this computer, to the address
// it was given for, and never along with a redirect.
class Assistant : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // "", "claude", "ollama", "anthropic" or "openai".
    Q_PROPERTY(QString provider MEMBER m_provider NOTIFY changed)
    // Of an Ollama or an OpenAI-compatible one.
    Q_PROPERTY(QString address MEMBER m_address NOTIFY changed)
    Q_PROPERTY(QString model MEMBER m_model NOTIFY changed)
    // Which keys are in the wallet, to be kept in the settings: opening the wallet to see could ask the user
    // for its password. "anthropic", or the address one is for.
    Q_PROPERTY(QStringList keys MEMBER m_keys NOTIFY changed)
    Q_PROPERTY(bool hasKey READ hasKey NOTIFY changed)
    // What's missing before anything can be asked, or "".
    Q_PROPERTY(QString missing READ missing NOTIFY changed)
    // The models the provider has, once asked for, and why there are none.
    Q_PROPERTY(QStringList models READ models NOTIFY modelsChanged)
    Q_PROPERTY(QString modelsProblem READ modelsProblem NOTIFY modelsChanged)
    Q_PROPERTY(bool lookingForModels READ lookingForModels NOTIFY modelsChanged)

public:
    explicit Assistant(QObject *parent = nullptr);

    // A conversation, as [{ role: "user" or "assistant", text }] with the question last. Not for Claude
    // Code, which keeps one of its own (ClaudeChat).
    Q_INVOKABLE AssistantReply *ask(const QVariantList &turns, const QString &instructions = {});
    // One answer to one text, from any of the providers: what the translator and the like need. The
    // instructions say what to do with it, and hold nothing of the user's (see ClaudeChat::instructions).
    Q_INVOKABLE AssistantReply *once(const QString &text, const QString &instructions);

    Q_INVOKABLE void lookForModels();
    // Puts the key of this provider in the wallet, or takes it out.
    Q_INVOKABLE void setKey(const QString &key);
    Q_INVOKABLE void forgetKey();

    QStringList models() const { return m_models; }
    QString modelsProblem() const { return m_modelsProblem; }
    bool lookingForModels() const { return m_looking != nullptr; }
    bool hasKey() const { return m_keys.contains(keyName()); }
    QString missing() const;

    // An address as it's used, or an empty one when it can't be: host alone, no name and password in it.
    static QUrl readAddress(const QString &text);
    static bool isLocal(const QUrl &url);

Q_SIGNALS:
    void changed();
    void modelsChanged();
    void keysEdited(const QStringList &keys);
    // problem is "" when it's in the wallet.
    void keySaved(const QString &problem);

protected:
    // The wallet and Anthropic's address; the tests have their own.
    virtual void readStore(const QString &name, const std::function<void(const QByteArray &data, bool opened)> &done);
    virtual void writeStore(const QString &name, const QByteArray &data, const std::function<void(const QString &problem)> &done);
    virtual void clearStore(const QString &name);
    virtual QUrl anthropic() const;

private:
    bool isOnline() const { return m_provider == QLatin1String("anthropic") || m_provider == QLatin1String("openai"); }
    AnswerStream::Kind kind() const;
    QUrl base() const;
    QString addressProblem() const;
    QString keyName() const;
    // The key, "" without one, or why it can't be had.
    void withKey(const std::function<void(const QByteArray &key, const QString &problem)> &done);
    QNetworkRequest request(const QString &path, const QByteArray &key) const;
    static QString problemOf(QNetworkReply *reply, const QByteArray &body, const QByteArray &key, const QUrl &base, const QString &provider);

    QNetworkAccessManager m_network;
    QString m_provider;
    QString m_address;
    QString m_model;
    QStringList m_keys;
    // The key last read, and whose it is.
    QByteArray m_key;
    QString m_keyOf;
    QStringList m_models;
    QString m_modelsProblem;
    QPointer<QNetworkReply> m_looking;
    int m_look = 0;
};
