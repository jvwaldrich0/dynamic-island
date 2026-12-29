#pragma once

#include <QObject>
#include <QStringList>
#include <qqmlintegration.h>

// Vitro Network: the devices that are new in the network, told by its service over D-Bus, and its window. The service only runs when the
// person turned it on there, says when something changed, and sends the notices itself. The island asks nothing of the network.
class NetworkLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Its window can be opened.
    Q_PROPERTY(bool installed READ installed NOTIFY changed)
    // The devices that weren't looked at yet, each as the service describes it: written by strangers, so always plain text.
    Q_PROPERTY(QStringList fresh READ fresh NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit NetworkLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroNetwork"));

    bool installed() const { return m_installed; }
    QStringList fresh() const { return m_fresh; }

    // Its window: "traffic", "ports", "devices" or "quality". None of them asks anything of the network by itself.
    Q_INVOKABLE void open(const QString &page);
    // Looks whether the app came or went.
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    void take(bool installed, const QStringList &fresh);

    QString m_app;
    bool m_installed = false;
    QStringList m_fresh;
};
