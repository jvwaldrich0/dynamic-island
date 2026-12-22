#include "codexusage.h"

#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>

#include <algorithm>

CodexUsage::CodexUsage(QObject *parent)
    : QObject(parent)
{
    m_timer.setInterval(2 * 60 * 1000);
    connect(&m_timer, &QTimer::timeout, this, [this] { refresh(); });
}

QString CodexUsage::sessionsFolder()
{
    const QString home = qEnvironmentVariable("CODEX_HOME");
    return (home.isEmpty() ? QDir::homePath() + QStringLiteral("/.codex") : home) + QStringLiteral("/sessions");
}

QVariantMap CodexUsage::parse(const QByteArray &lines, qint64 now)
{
    QVariantList limits;
    QString plan;
    qint64 readAt = 0;
    // Codex can have limits of their own for some models; the newest line of each counts.
    QSet<QString> seen;
    qsizetype end = lines.size();
    while (end > 0) {
        const qsizetype start = lines.lastIndexOf('\n', end - 1) + 1;
        const QByteArrayView line = QByteArrayView(lines).sliced(start, end - start);
        end = start - 1;
        if (line.indexOf("\"rate_limits\"") < 0)
            continue;
        const QJsonObject event = QJsonDocument::fromJson(line.toByteArray()).object();
        const QJsonObject rates = event.value(QStringLiteral("payload")).toObject().value(QStringLiteral("rate_limits")).toObject();
        if (rates.isEmpty())
            continue;
        const QString id = rates.value(QStringLiteral("limit_id")).toString(QStringLiteral("codex"));
        if (seen.contains(id))
            continue;
        seen.insert(id);
        const qint64 at = QDateTime::fromString(event.value(QStringLiteral("timestamp")).toString(), Qt::ISODateWithMs).toSecsSinceEpoch();
        if (seen.size() == 1) {
            readAt = at;
            plan = rates.value(QStringLiteral("plan_type")).toString();
        }
        const QString model = id == QLatin1String("codex") ? QString() : rates.value(QStringLiteral("limit_name")).toString(id);
        for (const char *which : {"primary", "secondary"}) {
            const QJsonObject window = rates.value(QLatin1String(which)).toObject();
            if (!window.value(QStringLiteral("used_percent")).isDouble())
                continue;
            const int minutes = window.value(QStringLiteral("window_minutes")).toInt();
            const qint64 resets = window.contains(QStringLiteral("resets_at"))
                ? qint64(window.value(QStringLiteral("resets_at")).toDouble())
                : at + qint64(window.value(QStringLiteral("resets_in_seconds")).toDouble());
            // Since it reset nobody has said how much is used.
            const bool over = resets > 0 && resets <= now;
            limits.append(QVariantMap{
                {QStringLiteral("key"), !model.isEmpty() ? QStringLiteral("model")
                     : minutes == 300 ? QStringLiteral("session") : minutes == 10080 ? QStringLiteral("weekly") : QStringLiteral("window")},
                {QStringLiteral("model"), model},
                {QStringLiteral("minutes"), minutes},
                {QStringLiteral("percent"), over ? QVariant() : QVariant(window.value(QStringLiteral("used_percent")).toDouble())},
                {QStringLiteral("resetsAt"), over ? 0 : resets},
            });
        }
    }
    if (limits.isEmpty())
        return {};
    return {
        {QStringLiteral("id"), QStringLiteral("codex")}, {QStringLiteral("name"), QStringLiteral("Codex")},
        {QStringLiteral("plan"), plan.isEmpty() ? plan : plan.at(0).toUpper() + plan.mid(1)},
        {QStringLiteral("status"), QStringLiteral("ok")}, {QStringLiteral("readAt"), readAt}, {QStringLiteral("limits"), limits},
    };
}

QVariantList CodexUsage::read(const QString &folder, qint64 now)
{
    QList<std::pair<QDateTime, QString>> files;
    QDirIterator it(folder, {QStringLiteral("*.jsonl")}, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        files.append({it.fileInfo().lastModified(), it.filePath()});
    }
    // A session that has just started has no limits yet, so the ones before it are tried too.
    const auto last = files.begin() + std::min<qsizetype>(5, files.size());
    std::partial_sort(files.begin(), last, files.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    for (auto file = files.begin(); file != last; ++file) {
        QFile session(file->second);
        if (!session.open(QIODevice::ReadOnly))
            continue;
        // Long sessions are many megabytes; the newest limits are near the end.
        constexpr qint64 kTail = 4 * 1024 * 1024;
        if (session.size() > kTail)
            session.seek(session.size() - kTail);
        const QVariantMap account = parse(session.readAll(), now);
        if (!account.isEmpty())
            return {account};
    }
    return {};
}

void CodexUsage::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on) {
        m_timer.start();
        refresh();
    } else {
        m_timer.stop();
        m_accounts.clear();
        Q_EMIT changed();
    }
    Q_EMIT enabledChanged();
}

void CodexUsage::refresh(bool force)
{
    Q_UNUSED(force)
    if (!m_enabled)
        return;
    const QString folder = sessionsFolder();
    const bool available = QDir(folder).exists();
    const QVariantList accounts = read(folder, QDateTime::currentSecsSinceEpoch());
    if (available == m_available && accounts == m_accounts)
        return;
    m_available = available;
    m_accounts = accounts;
    Q_EMIT changed();
}
