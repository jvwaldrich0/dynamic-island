#pragma once

#include <QObject>
#include <QVariantMap>
#include <qqmlintegration.h>

// The firewall of Vitro Firewall, told by its service over D-Bus. The service says when something changed, asks for the password of an
// administrator through its engine, and sends the notices. The island shows and asks: it changes no rule itself.
class FirewallLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // {installed (the part that protects), answers, set (it was turned on once), on, works, said (what is wrong), until (when a trial
    // goes back by itself, ms since 1970; 0 without one), mine (this service may answer it), blocked: {port, service, from, at}, none
    // of the last without one}. Empty without the app.
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)
    // A password is being asked for.
    Q_PROPERTY(bool asking READ asking NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit FirewallLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroFirewall"));

    QVariantMap state() const { return m_state; }
    bool asking() const { return m_asking; }

    // On is only a trial until keep(). Before it was turned on once, this opens its window, that asks which networks are home.
    Q_INVOKABLE void turn(bool on);
    Q_INVOKABLE void keep();
    Q_INVOKABLE void undo();
    // Its window: "firewall", "rules", "programs" or "options".
    Q_INVOKABLE void open(const QString &page);

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    void ask(const char *method, const QVariantList &arguments);
    void take(const QVariantMap &state);

    QString m_app;
    QVariantMap m_state;
    bool m_asking = false;
};
