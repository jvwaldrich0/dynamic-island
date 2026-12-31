#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QString>

// Reads an answer as it arrives from one of the three kinds of server, however its bytes are cut:
// Anthropic's Messages API and OpenAI's chat completions (server-sent events), and Ollama's /api/chat
// (a line of JSON at a time). What it doesn't know it skips.
class AnswerStream
{
public:
    enum Kind { Anthropic, OpenAi, Ollama };
    explicit AnswerStream(Kind kind)
        : m_kind(kind)
    {
    }

    void feed(const QByteArray &bytes);
    // No more is coming.
    void end();

    QString text() const { return m_text; }
    // The model that says it answered, "" until then.
    QString model() const { return m_model; }
    // The answer said that it was over.
    bool complete() const { return m_complete; }
    // What went wrong as the server tells it, or "".
    QString problem() const { return m_problem; }

    // The words in an error a server answers with, or "".
    static QString errorText(const QByteArray &body);

private:
    void line(QByteArray line);
    void event(const QByteArray &data);
    void anthropic(const QJsonObject &said);
    void openAi(const QJsonObject &said);
    void ollama(const QJsonObject &said);
    void add(const QString &text);
    void stopped(const QString &reason);
    static QString errorText(const QJsonObject &said);

    Kind m_kind;
    QByteArray m_buffer;
    QByteArray m_data;
    QString m_text;
    QString m_model;
    QString m_problem;
    bool m_complete = false;
};
