#pragma once

#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

// The services that failed, told by Vitro Logs over D-Bus. It listens to systemd and says when: nothing is asked in between.
class LogsLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // [{user, unit, name, description, reason, at (as Date.now()), times, old (from before it started), seen, running (again)}], the newest first.
    Q_PROPERTY(QVariantList failures READ failures NOTIFY changed)
    // Of those, how many are news: neither old nor seen.
    Q_PROPERTY(int fresh READ fresh NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit LogsLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroLogs"));

    QVariantList failures() const { return m_failures; }
    int fresh() const;

    // Its log, in the app's window. That it was seen comes back from there.
    Q_INVOKABLE void open(bool user, const QString &unit);
    // Empties the list.
    Q_INVOKABLE void forget();

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void take(const QVariantList &failures);
    void call(const QString &method, const QVariantList &arguments = {});

    QString m_app;
    QVariantList m_failures;
};
