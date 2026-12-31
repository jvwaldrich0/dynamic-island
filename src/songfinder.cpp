#include "songfinder.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QUrl>
#include <QtEndian>
#include <algorithm>
#include <cstdlib>
#include <sys/mman.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
constexpr qsizetype kAll = qsizetype(SongFinder::kRate) * 2 * SongFinder::kListenMs / 1000;
// Less than this isn't enough for a fingerprint.
constexpr qsizetype kLeast = kAll * 3 / 10;
// SongRec gives up on Shazam after 20 seconds.
constexpr int kAnswerMs = 25 * 1000;
constexpr qsizetype kMostAnswer = 4 * 1000 * 1000;
constexpr qsizetype kMostName = 300;
// Where SongRec finds the sound: a file that only exists in memory.
constexpr int kSoundFd = 3;
}

SongFinder::SongFinder(QObject *parent)
    : QObject(parent)
{
    m_limit.setSingleShot(true);
    connect(&m_limit, &QTimer::timeout, this, [this] {
        if (m_state == "listening"_L1)
            heard();
        else
            fail(u"Shazam didn't answer in time."_s);
    });
    look();
}

SongFinder::~SongFinder()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(1000);
    }
}

qreal SongFinder::progress() const { return m_state == "listening"_L1 ? qreal(qMin(m_sound.size(), kAll)) / kAll : m_state.isEmpty() ? 0 : 1; }

void SongFinder::look()
{
    const auto there = [](const QString &program) { return !QStandardPaths::findExecutable(program).isEmpty(); };
    m_missing = !there(u"songrec"_s) ? u"It needs SongRec, which isn't installed. The package is called songrec."_s
        : !there(u"parec"_s)         ? u"It needs parec, which isn't installed. It's in libpulse, or pulseaudio-utils on Debian and Ubuntu."_s
                                     : QString();
    Q_EMIT looked();
}

void SongFinder::setState(const QString &state)
{
    if (state == m_state)
        return;
    m_state = state;
    Q_EMIT stateChanged();
    Q_EMIT progressChanged();
}

void SongFinder::drop()
{
    m_limit.stop();
    if (QProcess *process = m_process) {
        m_process = nullptr;
        process->kill();
    }
    m_sound.fill('\0');
    m_sound.clear();
}

void SongFinder::stop()
{
    drop();
    setState({});
}

void SongFinder::clear()
{
    m_answer = {};
    m_problem.clear();
    Q_EMIT answered();
}

void SongFinder::fail(const QString &problem)
{
    drop();
    setState({});
    m_answer = {};
    m_problem = problem;
    Q_EMIT answered();
}

void SongFinder::start()
{
    if (!m_state.isEmpty())
        return;
    clear();
    look();
    if (!m_missing.isEmpty())
        return;
    auto *process = new QProcess(this);
    m_process = process;
    process->setStandardErrorFile(QProcess::nullDevice());
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        if (process != m_process)
            return;
        m_sound += process->readAllStandardOutput();
        Q_EMIT progressChanged();
        if (m_sound.size() >= kAll)
            heard();
    });
    const auto over = [this, process] {
        process->deleteLater();
        if (process == m_process)
            fail(m_microphone ? u"The microphone couldn't be heard."_s : u"What the computer plays couldn't be heard."_s);
    };
    connect(process, &QProcess::finished, this, over);
    connect(process, &QProcess::errorOccurred, this, [over](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            over();
    });
    setState(u"listening"_s);
    // Nothing may come from an output that plays nothing.
    m_limit.start(kListenMs + 1500);
    // Named, both of them: left to itself a recorder takes the microphone.
    process->start(u"parec"_s, {u"--device=%1"_s.arg(m_microphone ? "@DEFAULT_SOURCE@"_L1 : "@DEFAULT_MONITOR@"_L1), u"--raw"_s, u"--format=s16le"_s, u"--rate=%1"_s.arg(kRate),
                                u"--channels=1"_s, u"--latency-msec=100"_s, u"--client-name=waldrich-island"_s, u"--stream-name=What's playing"_s});
}

void SongFinder::heard()
{
    if (QProcess *process = m_process) {
        // Closed before anything is asked.
        m_process = nullptr;
        process->kill();
    }
    m_limit.stop();
    m_sound.truncate(kAll);
    if (m_sound.size() < kLeast || isSilent(m_sound))
        fail(m_microphone ? u"The microphone heard nothing. Nothing was sent."_s : u"Nothing is playing. Nothing was sent."_s);
    else
        ask();
}

bool SongFinder::isSilent(const QByteArray &samples)
{
    const auto *at = reinterpret_cast<const uchar *>(samples.constData());
    for (qsizetype i = 0; i + 1 < samples.size(); i += 2)
        if (std::abs(int(qFromLittleEndian<qint16>(at + i))) > 40)
            return false;
    return true;
}

QByteArray SongFinder::wav(const QByteArray &samples)
{
    const auto number = [](auto value) {
        QByteArray bytes(sizeof value, '\0');
        qToLittleEndian(value, bytes.data());
        return bytes;
    };
    return "RIFF" + number(quint32(36 + samples.size())) + "WAVEfmt " + number(quint32(16)) + number(quint16(1)) + number(quint16(1)) + number(quint32(kRate))
        + number(quint32(kRate * 2)) + number(quint16(2)) + number(quint16(16)) + "data" + number(quint32(samples.size())) + samples;
}

void SongFinder::ask()
{
    const QByteArray file = wav(m_sound);
    m_sound.fill('\0');
    m_sound.clear();
    const int memory = memfd_create("song", MFD_CLOEXEC);
    if (memory < 0 || write(memory, file.constData(), size_t(file.size())) != file.size()) {
        if (memory >= 0)
            close(memory);
        fail(u"The sound couldn't be handed to SongRec."_s);
        return;
    }
    auto *process = new QProcess(this);
    m_process = process;
    process->setStandardErrorFile(QProcess::nullDevice());
    process->setStandardInputFile(QProcess::nullDevice());
    // Only this program gets it. Two steps, as it may already be that number, and would then close with the start.
    process->setChildProcessModifier([memory] {
        const int copy = dup(memory);
        dup2(copy, kSoundFd);
        if (copy != kSoundFd)
            close(copy);
    });
    connect(process, &QProcess::stateChanged, this, [memory, open = true](QProcess::ProcessState state) mutable {
        // Ours can go once it has started, or hasn't.
        if (open && state != QProcess::Starting) {
            open = false;
            close(memory);
        }
    });
    const auto over = [this, process] {
        process->deleteLater();
        if (process != m_process)
            return;
        m_process = nullptr;
        if (process->error() == QProcess::FailedToStart || process->exitStatus() != QProcess::NormalExit || process->exitCode() != 0)
            return fail(u"Shazam couldn't be asked. Without internet it can't be, and after many questions it stops answering for a while."_s);
        const Answer answer = read(process->read(kMostAnswer));
        if (answer.title.isEmpty())
            return fail(u"It wasn't recognised."_s);
        drop();
        setState({});
        m_answer = answer;
        Q_EMIT answered();
    };
    connect(process, &QProcess::finished, this, over);
    connect(process, &QProcess::errorOccurred, this, [over](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            over();
    });
    setState(u"asking"_s);
    m_limit.start(kAnswerMs);
    // Not its "-" for the standard input, which it copies to a file on the disk first.
    process->start(u"songrec"_s, {u"audio-file-to-recognized-song"_s, u"/proc/self/fd/%1"_s.arg(kSoundFd)});
}

SongFinder::Answer SongFinder::read(const QByteArray &json)
{
    const QJsonObject track = QJsonDocument::fromJson(json).object()["track"_L1].toObject();
    const auto plain = [&track](QLatin1StringView key) { return track[key].toString().simplified().left(kMostName); };
    const QUrl url(track["url"_L1].toString(), QUrl::StrictMode);
    const bool fine = url.isValid() && url.scheme() == "https"_L1 && !url.host().isEmpty() && url.userInfo().isEmpty();
    return {plain("title"_L1), plain("subtitle"_L1), fine ? url.toString(QUrl::FullyEncoded) : QString()};
}
