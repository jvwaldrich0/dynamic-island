#include "claudechat.h"

#include <QDate>
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcessEnvironment>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
constexpr int kKeptMs = 3 * 60 * 1000;
}

ClaudeChat::ClaudeChat(QObject *parent)
    : QObject(parent)
{
    m_drawing.setSingleShot(true);
    m_drawing.setInterval(40);
    connect(&m_drawing, &QTimer::timeout, this, &ClaudeChat::answerChanged);
    m_idle.setSingleShot(true);
    m_idle.setInterval(kKeptMs);
    connect(&m_idle, &QTimer::timeout, this, &ClaudeChat::shut);
    look();
}

ClaudeChat::~ClaudeChat()
{
    shut();
}

QString ClaudeChat::program()
{
    const QString found = QStandardPaths::findExecutable(u"claude"_s);
    if (!found.isEmpty())
        return found;
    // Started with the session, the island may not have the shell's PATH.
    const QString home = QDir::homePath();
    return QStandardPaths::findExecutable(u"claude"_s, {home + u"/.local/bin"_s, home + u"/.claude/local"_s, u"/usr/local/bin"_s});
}

void ClaudeChat::look()
{
    const bool available = !program().isEmpty();
    if (available == m_available)
        return;
    m_available = available;
    Q_EMIT availableChanged();
}

void ClaudeChat::start()
{
    auto *process = new QProcess(this);
    m_process = process;
    auto environment = QProcessEnvironment::systemEnvironment();
    // With a key here Claude Code would bill that instead of using the plan it's signed in to.
    for (const auto &name : {u"ANTHROPIC_API_KEY"_s, u"ANTHROPIC_AUTH_TOKEN"_s, u"CLAUDECODE"_s, u"CLAUDE_CODE_ENTRYPOINT"_s})
        environment.remove(name);
    process->setProcessEnvironment(environment);
    const QString folder = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + u"/chat"_s;
    QDir().mkpath(folder);
    process->setWorkingDirectory(folder);

    const QString system = u"You answer questions typed into a desktop search box, in a small floating window. "
                           "Reply in the language of the question. Give the answer first and keep it short, with more only when the question needs it. "
                           "Use Markdown sparingly: no headings in short answers. Search the web, without announcing it, only for things that may have changed "
                           "or that you aren't sure of, and then name your sources as links. You can't see this computer, its files or its apps. Today is %1."_s
                               .arg(QLocale::c().toString(QDate::currentDate(), u"dddd, d MMMM yyyy"_s));
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        while (process == m_process && process->canReadLine())
            read(process->readLine());
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (process != m_process || error != QProcess::FailedToStart)
            return;
        m_process = nullptr;
        process->deleteLater();
        finish(u"Claude Code couldn't be started."_s);
    });
    connect(process, &QProcess::finished, this, [this, process] {
        process->deleteLater();
        if (process != m_process)
            return;
        while (process->canReadLine())
            read(process->readLine());
        m_process = nullptr;
        const QString said = QString::fromUtf8(process->readAllStandardError()).trimmed();
        finish(said.isEmpty() ? u"Claude Code stopped before answering."_s : said.right(400));
    });
    // "sonnet" is always the newest one. Nothing is saved: a conversation is gone once it's closed.
    process->start(program(),
                   {u"-p"_s, u"--model"_s, u"sonnet"_s, u"--effort"_s, u"low"_s, u"--safe-mode"_s, u"--tools"_s, u"WebSearch"_s, u"--allowedTools"_s, u"WebSearch"_s,
                    u"--permission-prompts"_s, u"none"_s, u"--strict-mcp-config"_s, u"--no-chrome"_s, u"--disable-slash-commands"_s, u"--no-session-persistence"_s,
                    u"--input-format"_s, u"stream-json"_s, u"--output-format"_s, u"stream-json"_s, u"--include-partial-messages"_s, u"--verbose"_s,
                    u"--system-prompt"_s, system});
}

void ClaudeChat::ask(const QString &question, const QString &earlier)
{
    if (busy() || question.trimmed().isEmpty())
        return;
    m_idle.stop();
    m_signedOut = false;
    m_answer.clear();
    Q_EMIT answerChanged();
    setStage(u"thinking"_s);
    QString text = question;
    if (!m_process) {
        start();
        if (!earlier.isEmpty())
            text = earlier + question;
    }
    if (!m_process)
        return;
    const QJsonObject message{{u"type"_s, u"user"_s}, {u"message"_s, QJsonObject{{u"role"_s, u"user"_s}, {u"content"_s, text}}}};
    m_process->write(QJsonDocument(message).toJson(QJsonDocument::Compact) + '\n');
}

void ClaudeChat::stop()
{
    if (m_drawing.isActive()) {
        m_drawing.stop();
        Q_EMIT answerChanged();
    }
    shut();
    setStage({});
}

void ClaudeChat::shut()
{
    m_idle.stop();
    QProcess *process = m_process;
    m_process = nullptr;
    if (!process)
        return;
    process->closeWriteChannel();
    process->terminate();
    QTimer::singleShot(2000, process, &QProcess::kill);
}

void ClaudeChat::setStage(const QString &stage)
{
    if (stage == m_stage)
        return;
    m_stage = stage;
    Q_EMIT stageChanged();
}

void ClaudeChat::setModel(const QString &model)
{
    if (model.isEmpty() || model == m_model)
        return;
    m_model = model;
    Q_EMIT modelChanged();
}

void ClaudeChat::finish(const QString &problem)
{
    if (!busy())
        return;
    m_drawing.stop();
    Q_EMIT answerChanged();
    setStage({});
    if (m_process)
        m_idle.start();
    Q_EMIT finished(problem);
}

void ClaudeChat::read(const QByteArray &line)
{
    const QJsonObject said = QJsonDocument::fromJson(line).object();
    const QString type = said.value("type"_L1).toString();
    if (type == "system"_L1) {
        setModel(said.value("model"_L1).toString());
    } else if (type == "stream_event"_L1) {
        // Its web search reports from inside a tool; only its own words count.
        if (!busy() || said.value("parent_tool_use_id"_L1).isString())
            return;
        const QJsonObject event = said.value("event"_L1).toObject();
        const QString what = event.value("type"_L1).toString();
        if (what == "message_start"_L1) {
            setStage(u"thinking"_s);
        } else if (what == "content_block_start"_L1) {
            const QString block = event.value("content_block"_L1).toObject().value("type"_L1).toString();
            if (block == "text"_L1) {
                if (!m_answer.isEmpty())
                    m_answer += "\n\n"_L1;
            } else if (block.endsWith("tool_use"_L1)) {
                setStage(u"searching"_s);
            }
        } else if (what == "content_block_delta"_L1) {
            const QString text = event.value("delta"_L1).toObject().value("text"_L1).toString();
            if (text.isEmpty())
                return;
            m_answer += text;
            setStage(u"writing"_s);
            if (!m_drawing.isActive())
                m_drawing.start();
        }
    } else if (type == "assistant"_L1) {
        if (said.value("error"_L1).toString() == "authentication_failed"_L1)
            m_signedOut = true;
    } else if (type == "result"_L1) {
        const QString result = said.value("result"_L1).toString().trimmed();
        const bool failed = said.value("is_error"_L1).toBool() || said.value("subtype"_L1).toString() != "success"_L1;
        if (!failed && m_answer.trimmed().isEmpty())
            m_answer = result;
        finish(!failed ? QString() : m_signedOut ? u"signin"_s : result.isEmpty() ? u"Claude Code couldn't answer."_s : result);
    }
}
