#include "claudeusage.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

ClaudeUsage::ClaudeUsage(QObject *parent)
    : QObject(parent)
{
    m_timer.setInterval(5 * 60 * 1000);
    connect(&m_timer, &QTimer::timeout, this, [this] { refresh(); });
    m_process.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(&m_process, &QProcess::finished, this, [this] {
        bool ok = false;
        const QVariantList accounts = parse(m_process.readAllStandardOutput(), &ok);
        // A failed reading keeps the last good one.
        if (ok && m_enabled)
            m_accounts = accounts;
        Q_EMIT changed();
    });
    connect(&m_process, &QProcess::errorOccurred, this, &ClaudeUsage::changed);
}

QString ClaudeUsage::findScript()
{
    return QStandardPaths::locate(QStandardPaths::GenericDataLocation,
                                  QStringLiteral("plasma/plasmoids/lu.waldrich.usageforclaude/contents/code/usage_for_claude.py"));
}

QVariantList ClaudeUsage::parse(const QByteArray &json, bool *ok)
{
    const QJsonValue accounts = QJsonDocument::fromJson(json).object().value(QStringLiteral("accounts"));
    if (ok)
        *ok = accounts.isArray();
    return accounts.toArray().toVariantList();
}

void ClaudeUsage::setEnabled(bool on)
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

void ClaudeUsage::refresh(bool force)
{
    if (!m_enabled || loading())
        return;
    // Looked for each time, so the widget can be installed while the island runs.
    m_script = findScript();
    if (!m_script.isEmpty()) {
        QStringList args{QStringLiteral("-I"), m_script};
        if (force)
            args << QStringLiteral("--force");
        m_process.start(QStringLiteral("python3"), args, QIODevice::ReadOnly);
    }
    Q_EMIT changed();
}
