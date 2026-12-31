#include "answerstream.h"

#include <QJsonArray>
#include <QJsonDocument>

using namespace Qt::StringLiterals;

namespace
{
// Far more than any answer; a server that goes on for ever stops here.
constexpr qsizetype kMostText = 2 * 1000 * 1000;
constexpr qsizetype kMostLine = 4 * 1000 * 1000;
}

void AnswerStream::feed(const QByteArray &bytes)
{
    // Whole lines only, so a letter of several bytes is never cut.
    m_buffer += bytes;
    qsizetype from = 0;
    for (qsizetype at; (at = m_buffer.indexOf('\n', from)) >= 0; from = at + 1)
        line(m_buffer.mid(from, at - from));
    m_buffer.remove(0, from);
    if (m_buffer.size() > kMostLine) {
        m_buffer.clear();
        m_problem = u"The answer couldn't be read."_s;
    }
}

void AnswerStream::end()
{
    // The last line may come without its end.
    if (!m_buffer.isEmpty())
        line(std::exchange(m_buffer, {}));
    if (m_kind != Ollama)
        line({});
}

void AnswerStream::line(QByteArray line)
{
    if (line.endsWith('\r'))
        line.chop(1);
    if (m_kind == Ollama) {
        if (!line.trimmed().isEmpty())
            event(line);
        return;
    }
    // An empty line ends an event, whose data may be on several. The other fields say nothing the data doesn't.
    if (line.isEmpty()) {
        if (!m_data.isEmpty())
            event(std::exchange(m_data, {}));
    } else if (line.startsWith("data:")) {
        if (!m_data.isEmpty())
            m_data += '\n';
        m_data += line.mid(line.startsWith("data: ") ? 6 : 5);
    }
}

void AnswerStream::event(const QByteArray &data)
{
    if (m_complete || !m_problem.isEmpty())
        return;
    if (m_kind == OpenAi && data.trimmed() == "[DONE]") {
        m_complete = true;
        return;
    }
    const QJsonObject said = QJsonDocument::fromJson(data).object();
    if (const QString error = errorText(said); !error.isEmpty()) {
        m_problem = error;
        return;
    }
    if (m_kind == Anthropic)
        anthropic(said);
    else if (m_kind == OpenAi)
        openAi(said);
    else
        ollama(said);
}

void AnswerStream::anthropic(const QJsonObject &said)
{
    const QString type = said["type"_L1].toString();
    if (type == "message_start"_L1) {
        m_model = said["message"_L1]["model"_L1].toString();
    } else if (type == "content_block_start"_L1) {
        const QJsonValue block = said["content_block"_L1];
        if (block["type"_L1].toString() == "text"_L1) {
            if (!m_text.isEmpty())
                add(u"\n\n"_s);
            add(block["text"_L1].toString());
        }
    } else if (type == "content_block_delta"_L1) {
        if (said["delta"_L1]["type"_L1].toString() == "text_delta"_L1)
            add(said["delta"_L1]["text"_L1].toString());
    } else if (type == "message_delta"_L1) {
        stopped(said["delta"_L1]["stop_reason"_L1].toString());
    } else if (type == "message_stop"_L1) {
        m_complete = true;
    }
}

void AnswerStream::openAi(const QJsonObject &said)
{
    if (const QString model = said["model"_L1].toString(); !model.isEmpty())
        m_model = model;
    const QJsonValue choice = said["choices"_L1][0];
    add(choice["delta"_L1]["content"_L1].toString());
    add(choice["delta"_L1]["refusal"_L1].toString());
    if (const QString reason = choice["finish_reason"_L1].toString(); !reason.isEmpty()) {
        // Not every server says [DONE] after it.
        stopped(reason);
        m_complete = m_problem.isEmpty();
    }
}

void AnswerStream::ollama(const QJsonObject &said)
{
    if (const QString model = said["model"_L1].toString(); !model.isEmpty())
        m_model = model;
    add(said["message"_L1]["content"_L1].toString());
    if (said["done"_L1].toBool()) {
        stopped(said["done_reason"_L1].toString());
        m_complete = m_problem.isEmpty();
    }
}

void AnswerStream::add(const QString &text)
{
    m_text += text;
    if (m_text.size() > kMostText) {
        m_text.truncate(kMostText);
        m_problem = u"The answer was too long and was cut off."_s;
    }
}

void AnswerStream::stopped(const QString &reason)
{
    if (reason == "refusal"_L1 || reason == "content_filter"_L1)
        m_problem = u"The provider declined to answer this."_s;
    else if (reason == "max_tokens"_L1 || reason == "length"_L1 || reason == "model_context_window_exceeded"_L1)
        m_problem = u"The answer reached the most the model writes at once and was cut off."_s;
}

QString AnswerStream::errorText(const QJsonObject &said)
{
    const QJsonValue error = said["error"_L1];
    if (error.isString())
        return error.toString().simplified();
    if (!error.isObject())
        return {};
    const QString message = error["message"_L1].toString().simplified();
    return message.isEmpty() ? u"The server reported an error."_s : message;
}

QString AnswerStream::errorText(const QByteArray &body) { return errorText(QJsonDocument::fromJson(body).object()); }
