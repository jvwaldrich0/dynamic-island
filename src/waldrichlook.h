#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantMap>
#include <qqmlintegration.h>

// The look shared by the Waldrich desktop, as `waldrich-look show --json` tells it, read again each
// time its definition changes. The island works the same without it.
class WaldrichLook : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // { mode, reducedMotion, highContrast, colors: { accent, onAccent, link }, … }; empty when no look is
    // applied, or the command is missing or fails.
    Q_PROPERTY(QVariantMap look READ look NOTIFY changed)

public:
    explicit WaldrichLook(QObject *parent = nullptr);
    ~WaldrichLook() override;

    QVariantMap look() const { return m_look; }
    void setTimeout(int ms) { m_timeout.setInterval(ms); }

    // Empty for anything but a valid look that is applied.
    static QVariantMap parse(const QByteArray &json);

Q_SIGNALS:
    void changed();

private:
    void watch();
    void read();
    void setLook(const QVariantMap &look);

    QFileSystemWatcher m_watcher;
    QTimer m_settle;
    QTimer m_timeout;
    QProcess m_proc;
    bool m_again = false;
    QVariantMap m_look;
};
