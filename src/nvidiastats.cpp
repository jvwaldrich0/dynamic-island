#include "nvidiastats.h"

#include <QDir>
#include <QFile>
#include <QStandardPaths>

#include <cmath>

namespace
{
const QString kFields = QStringLiteral("name,driver_version,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,clocks.gr,fan.speed");

QString readLine(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromLatin1(f.readAll()).trimmed() : QString();
}
}

NvidiaStats::NvidiaStats(QObject *parent)
    : QObject(parent)
    , m_program(QStandardPaths::findExecutable(QStringLiteral("nvidia-smi")))
{
    m_timer.setInterval(3000);
    connect(&m_timer, &QTimer::timeout, this, &NvidiaStats::read);
}

void NvidiaStats::setEnabled(bool on)
{
    if (m_enabled == on)
        return;
    m_enabled = on;
    if (on && available()) {
        m_timer.start();
        read();
    } else {
        m_timer.stop();
    }
    Q_EMIT enabledChanged();
}

QVariantMap NvidiaStats::parse(const QString &line)
{
    const QStringList f = line.split(QLatin1Char(','));
    if (f.size() != kFields.count(QLatin1Char(',')) + 1)
        return {};
    // "[N/A]" and the like are not numbers.
    const auto number = [&f](int i) {
        bool ok = false;
        const double v = f.at(i).trimmed().toDouble(&ok);
        return ok ? int(std::lround(v)) : -1;
    };
    return {{QStringLiteral("name"), f.at(0).trimmed()},
            {QStringLiteral("driver"), f.at(1).trimmed()},
            {QStringLiteral("use"), number(2)},
            {QStringLiteral("heat"), number(3)},
            {QStringLiteral("memoryUsed"), number(4)},
            {QStringLiteral("memoryTotal"), number(5)},
            {QStringLiteral("power"), number(6)},
            {QStringLiteral("clock"), number(7)},
            {QStringLiteral("fan"), number(8)}};
}

bool NvidiaStats::sleeping(const QString &devices)
{
    bool found = false;
    const QStringList names = QDir(devices).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &name : names) {
        const QString d = devices + QLatin1Char('/') + name + QLatin1Char('/');
        // Class 0x03: display. The card's sound device sleeps on its own.
        if (readLine(d + QStringLiteral("vendor")) != QLatin1String("0x10de") || !readLine(d + QStringLiteral("class")).startsWith(QLatin1String("0x03")))
            continue;
        found = true;
        if (readLine(d + QStringLiteral("power/runtime_status")) != QLatin1String("suspended"))
            return false;
    }
    return found;
}

void NvidiaStats::read()
{
    if (m_process)
        return;
    const bool asleep = sleeping(QStringLiteral("/sys/bus/pci/devices"));
    if (asleep != m_asleep) {
        m_asleep = asleep;
        Q_EMIT changed();
    }
    if (asleep)
        return;
    auto *process = new QProcess(this);
    m_process = process;
    connect(process, &QProcess::finished, this, [this, process] {
        // With several cards, the first.
        const QVariantMap card = parse(QString::fromUtf8(process->readAllStandardOutput()).section(QLatin1Char('\n'), 0, 0));
        process->deleteLater();
        m_process = nullptr;
        if (card != m_card) {
            m_card = card;
            Q_EMIT changed();
        }
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        process->deleteLater();
        m_process = nullptr;
    });
    // A driver in trouble can leave nvidia-smi hanging.
    QTimer::singleShot(10000, process, &QProcess::kill);
    process->start(m_program, {QStringLiteral("--query-gpu=") + kFields, QStringLiteral("--format=csv,noheader,nounits")});
}
