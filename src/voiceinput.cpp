#include "voiceinput.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcessEnvironment>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
QString venv() { return QDir::homePath() + u"/.local/share/whisper/venv"_s; }
}

VoiceInput::VoiceInput(QObject *parent)
    : QObject(parent)
{
}

VoiceInput::~VoiceInput()
{
    // Not left to QProcess, which would wait for it.
    if (m_process) {
        m_process->kill();
        m_process->waitForFinished(1000);
    }
}

bool VoiceInput::available()
{
    return QFileInfo(venv() + u"/bin/python"_s).isExecutable();
}

QString VoiceInput::missing()
{
    if (!available())
        return u"It needs Whisper in ~/.local/share/whisper, which isn't there. Run waldrich-island-whisper in a terminal to set it up."_s;
    if (QStandardPaths::findExecutable(u"pw-record"_s).isEmpty())
        return u"It needs pw-record, which comes with PipeWire."_s;
    return {};
}

void VoiceInput::start(const QStringList &names)
{
    if (m_process)
        return;
    QFile script(u":/data/voice.py"_s);
    if (!available() || !script.open(QIODevice::ReadOnly)) {
        Q_EMIT failed(u"Whisper isn't installed."_s);
        return;
    }
    auto *process = new QProcess(this);
    m_process = process;
    auto environment = QProcessEnvironment::systemEnvironment();
    // The model is on the disk already.
    environment.insert(u"HF_HUB_OFFLINE"_s, u"1"_s);
    // The graphics card's libraries that came with Whisper.
    QStringList libraries;
    const QDir lib(venv() + u"/lib"_s);
    for (const QString &python : lib.entryList({u"python3*"_s}, QDir::Dirs)) {
        const QDir nvidia(lib.filePath(python) + u"/site-packages/nvidia"_s);
        for (const QString &name : nvidia.entryList(QDir::Dirs | QDir::NoDotAndDotDot))
            libraries << nvidia.filePath(name) + u"/lib"_s;
    }
    if (!libraries.isEmpty())
        environment.insert(u"LD_LIBRARY_PATH"_s, libraries.join(u':'));
    process->setProcessEnvironment(environment);
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        while (process == m_process && process->canReadLine())
            read(process->readLine());
    });
    const auto over = [this, process] {
        process->deleteLater();
        if (process != m_process)
            return;
        m_process = nullptr;
        setState({});
        const QString said = QString::fromUtf8(process->readAllStandardError()).trimmed();
        Q_EMIT failed(said.isEmpty() ? u"Listening stopped."_s : said.section(u'\n', -1));
    };
    connect(process, &QProcess::finished, this, over);
    connect(process, &QProcess::errorOccurred, this, [over](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            over();
    });
    setState(u"listening"_s);
    // shortcut: Portuguese only, like ditar's default; a setting when another language is wanted.
    process->start(venv() + u"/bin/python"_s, {u"-c"_s, QString::fromUtf8(script.readAll()), u"pt"_s, names.join(u", "_s)});
}

void VoiceInput::finish()
{
    if (m_process && m_state == "listening"_L1)
        m_process->write("\n");
}

void VoiceInput::cancel()
{
    QProcess *process = m_process;
    m_process = nullptr;
    setState({});
    // The recorder ends with it: nobody reads what it writes any more.
    if (process)
        process->kill();
}

void VoiceInput::setState(const QString &state)
{
    if (state == m_state)
        return;
    m_state = state;
    m_level = 0;
    Q_EMIT levelChanged();
    Q_EMIT stateChanged();
}

void VoiceInput::read(const QByteArray &line)
{
    const QJsonObject said = QJsonDocument::fromJson(line).object();
    if (said.contains("level"_L1)) {
        m_level = said.value("level"_L1).toDouble();
        Q_EMIT levelChanged();
    } else if (said.contains("writing"_L1)) {
        setState(u"writing"_s);
    } else if (said.contains("text"_L1) || said.contains("problem"_L1)) {
        // It has nothing more to say, and frees the graphics card as it ends.
        m_process = nullptr;
        setState({});
        if (said.contains("text"_L1))
            Q_EMIT heard(said.value("text"_L1).toString());
        else
            Q_EMIT failed(said.value("problem"_L1).toString());
    }
}
