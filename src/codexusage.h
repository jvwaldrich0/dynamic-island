#pragma once

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

// How much of each Codex limit is used, for the usage addon. Codex writes the limits it was told
// about in its session files on this computer, so nothing is asked of anyone: the numbers are as
// fresh as Codex's last use.
class CodexUsage : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // What every assistant's source has; see A.usageAccounts in addons.js.
    Q_PROPERTY(QString assistant MEMBER m_assistant CONSTANT)
    Q_PROPERTY(QString name MEMBER m_name CONSTANT)
    Q_PROPERTY(QString tint MEMBER m_tint CONSTANT)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // Codex has been used on this computer.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // [{ id, name, plan, status, readAt, limits: [{ key, percent, resetsAt, minutes, model }] }], times in seconds.
    Q_PROPERTY(QVariantList accounts READ accounts NOTIFY changed)

public:
    explicit CodexUsage(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool available() const { return m_available; }
    QVariantList accounts() const { return m_accounts; }

    Q_INVOKABLE void refresh(bool force = false);

    // $CODEX_HOME/sessions, or ~/.codex/sessions.
    static QString sessionsFolder();
    // The newest limits under the folder, or an empty list.
    static QVariantList read(const QString &folder, qint64 now);
    // The newest limits in a session's lines, or an empty map.
    static QVariantMap parse(const QByteArray &lines, qint64 now);

Q_SIGNALS:
    void enabledChanged();
    void changed();

private:
    const QString m_assistant = QStringLiteral("codex");
    const QString m_name = QStringLiteral("Codex");
    const QString m_tint = QStringLiteral("#19a784");
    bool m_enabled = false;
    bool m_available = false;
    QVariantList m_accounts;
    QTimer m_timer;
};
