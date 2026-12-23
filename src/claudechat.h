#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QString>
#include <QTimer>
#include <qqmlintegration.h>

// Answers for the search, from the newest Sonnet. It runs the Claude Code installed here, signed in
// as it already is, and never opens that sign-in. Claude Code gets no tools but its web search, none
// of the user's own settings, and an empty folder, so an answer can't read or change anything here.
class ClaudeChat : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Claude Code is installed. Looked up again by look().
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY stageChanged)
    // "" while idle, else "thinking", "searching" (the web) or "writing".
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
    QString answer() const { return m_answer; }
    QString model() const { return m_model; }

    Q_INVOKABLE void look();
    // earlier is the conversation so far as text. It's only sent when Claude Code has to be started
    // again and has forgotten it.
    Q_INVOKABLE void ask(const QString &question, const QString &earlier = {});
    // Gives up on the answer being written; nothing is reported as finished.
    Q_INVOKABLE void stop();

    // One line of what Claude Code prints.
    void read(const QByteArray &line);

Q_SIGNALS:
    void availableChanged();
    void stageChanged();
    void answerChanged();
    void modelChanged();
    // problem is "" when it went well, "signin" when Claude Code isn't signed in, else what it said.
    void finished(const QString &problem);

private:
    static QString program();
    void start();
    void shut();
    void setStage(const QString &stage);
    void setModel(const QString &model);
    void finish(const QString &problem);

    QPointer<QProcess> m_process;
    // Words come faster than they're worth drawing.
    QTimer m_drawing;
    // Claude Code takes memory while it waits for the next question.
    QTimer m_idle;
    QString m_stage;
    QString m_answer;
    QString m_model;
    bool m_signedOut = false;
    bool m_available = false;
};
