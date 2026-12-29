#pragma once

#include <QObject>
#include <QVariantMap>
#include <qqmlintegration.h>

// The last backup and the one that is being made, told by Vitro Backup over D-Bus. Its service says when something changed:
// nothing is asked in between. It also sends the notices, one for each trouble; the island only shows how things are.
class BackupLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // {made (there is a plan), good (when the last complete backup ended, in ms, or 0), late, say (what is wrong, or ""), waitsSay (what it waits for),
    // target, kind ("backup", "restore", ... or "" at rest), percent (-1 unknown), bytes, total}. Empty without the app.
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit BackupLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroBackup"));

    QVariantMap state() const { return m_state; }

    // Its window: "overview" or "restore".
    Q_INVOKABLE void open(const QString &page);
    Q_INVOKABLE void backup();
    Q_INVOKABLE void stop();

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void take(const QVariantMap &state);
    void call(const QString &name, const QString &path, const QString &method, const QVariantList &arguments = {});

    QString m_app;
    QVariantMap m_state;
};
