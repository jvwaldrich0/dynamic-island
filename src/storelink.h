#pragma once

#include <QObject>
#include <QVariantMap>
#include <qqmlintegration.h>

// The updates that wait and what is being installed, told by Vitro Store over D-Bus. Its service says when something changed:
// nothing is asked in between.
class StoreLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // {count, packages, apps, firmware, checking, problem, active, asking (for the password), title, percent (-1 unknown), restart}.
    // Empty without the app.
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit StoreLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroStore"));

    QVariantMap state() const { return m_state; }

    // Its window: "updates" or "job". Nothing is installed from here, only there after the list was seen.
    Q_INVOKABLE void open(const QString &page);
    // Asks the sources now.
    Q_INVOKABLE void look();

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void take(const QVariantMap &state);
    void call(const QString &method, const QVariantList &arguments);

    QString m_app;
    QVariantMap m_state;
};
