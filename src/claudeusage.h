#pragma once

#include <QObject>
#include <QProcess>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

// How much of each Claude limit is used, for the Claude usage addon. The numbers come from the
// collector of the "Usage for Claude" Plasma widget, which has to be installed: it never reads the
// sign-in and spends no tokens, and its cache means the two together ask no more often than one.
class ClaudeUsage : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // What every assistant's source has; see A.usageAccounts in addons.js.
    Q_PROPERTY(QString assistant MEMBER m_assistant CONSTANT)
    Q_PROPERTY(QString name MEMBER m_name CONSTANT)
    Q_PROPERTY(QString tint MEMBER m_tint CONSTANT)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // The widget is installed.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool loading READ loading NOTIFY changed)
    // [{ id, name, plan, status, limits: [{ key, percent, resetsAt }] }] as the collector prints them.
    Q_PROPERTY(QVariantList accounts READ accounts NOTIFY changed)

public:
    explicit ClaudeUsage(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool available() const { return !m_script.isEmpty(); }
    bool loading() const { return m_process.state() != QProcess::NotRunning; }
    QVariantList accounts() const { return m_accounts; }
    // The accounts in the collector's output; ok tells an unreadable answer from an empty one.
    static QVariantList parse(const QByteArray &json, bool *ok = nullptr);
    static QString findScript();

    Q_INVOKABLE void refresh(bool force = false);

Q_SIGNALS:
    void enabledChanged();
    void changed();

private:
    const QString m_assistant = QStringLiteral("claude");
    const QString m_name = QStringLiteral("Claude");
    const QString m_tint = QStringLiteral("#d97757");
    bool m_enabled = false;
    QString m_script;
    QVariantList m_accounts;
    QProcess m_process;
    QTimer m_timer;
};
