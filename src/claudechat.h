#pragma once

#include <QObject>
#include <QHash>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

// Answers for the search, from the newest Sonnet. It runs the Claude Code installed here, signed in
// as it already is, and never opens that sign-in. Claude Code gets its web search, none of the user's
// own settings and an empty folder. With terminal it can run commands too: the ones that only look
// things up or open an installed app run by themselves, and any other waits for an answer to it.
class ClaudeChat : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Claude Code is installed. Looked up again by look().
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY stageChanged)
    // It may run commands.
    Q_PROPERTY(bool terminal READ terminal WRITE setTerminal NOTIFY terminalChanged)
    // Every command may run without asking, for as long as this is on.
    Q_PROPERTY(bool trusted MEMBER m_trusted)
    // It gets no tools at all, not even the web search: for the sidebar's assistant and Assistant::once().
    Q_PROPERTY(bool talksOnly MEMBER m_talksOnly)
    // What it's told to be, in place of the usual words. They're on its command line, where other programs
    // can read them: nothing of the user's goes here.
    Q_PROPERTY(QString instructions MEMBER m_instructions)
    // The apps it may open without asking: { key, title }, as in AppSearch.
    Q_PROPERTY(QVariantList apps MEMBER m_apps)
    // The commands of the answer so far: { id, command, state, output }. state is "asks", "running",
    // "done", "failed" or "refused".
    Q_PROPERTY(QVariantList commands READ commands NOTIFY commandsChanged)
    // "" while idle, else "thinking", "searching" (the web), "running" (a command), "asking" (whether
    // to run one) or "writing".
    Q_PROPERTY(QString stage READ stage NOTIFY stageChanged)
    // The answer so far, as Markdown.
    Q_PROPERTY(QString answer READ answer NOTIFY answerChanged)
    // As Claude Code names it, "claude-sonnet-5-6"; "" until the first answer.
    Q_PROPERTY(QString model READ model NOTIFY modelChanged)

public:
    explicit ClaudeChat(QObject *parent = nullptr);
    ~ClaudeChat() override;

    bool available() const { return m_available; }
    bool busy() const { return !m_stage.isEmpty(); }
    QString stage() const { return m_stage; }
    bool terminal() const { return m_terminal; }
    void setTerminal(bool on);
    QVariantList commands() const { return m_commands; }
    QString answer() const { return m_answer; }
    QString model() const { return m_model; }

    // Where Claude Code is, or "".
    static QString program();
    // How an assistant without any tools is told to answer.
    static QString talking();
    Q_INVOKABLE void look();
    // earlier is the conversation so far as text. It's only sent when Claude Code has to be started
    // again and has forgotten it.
    Q_INVOKABLE void ask(const QString &question, const QString &earlier = {});
    // Gives up on the answer being written; nothing is reported as finished.
    Q_INVOKABLE void stop();

    // For a command that asks.
    Q_INVOKABLE void allow(const QString &id, bool yes);

    // One line of what Claude Code prints.
    void read(const QByteArray &line);

Q_SIGNALS:
    void availableChanged();
    void terminalChanged();
    void commandsChanged();
    void stageChanged();
    void answerChanged();
    void modelChanged();
    // problem is "" when it went well, "signin" when Claude Code isn't signed in, else what it said.
    void finished(const QString &problem);

private:
    void start();
    void shut();
    void setStage(const QString &stage);
    void setModel(const QString &model);
    void finish(const QString &problem);
    void send(const QJsonObject &message);
    void permission(const QString &request, const QJsonObject &input, bool yes);
    void setCommand(const QString &id, const QVariantMap &values);
    QString stateOf(const QString &id) const;
    bool opensApp(const QString &command) const;

    // A request of Claude Code's that waits for allow(), by the command's id.
    struct Asked {
        QString request;
        QJsonObject input;
    };
    QHash<QString, Asked> m_asked;
    QVariantList m_commands;
    QVariantList m_apps;
    QPointer<QProcess> m_process;
    // Words come faster than they're worth drawing.
    QTimer m_drawing;
    // Claude Code takes memory while it waits for the next question.
    QTimer m_idle;
    QString m_stage;
    QString m_answer;
    QString m_model;
    bool m_terminal = false;
    bool m_trusted = false;
    bool m_talksOnly = false;
    QString m_instructions;
    bool m_signedOut = false;
    bool m_available = false;
};
