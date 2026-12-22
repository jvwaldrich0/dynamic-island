#pragma once

#include <QDBusConnection>
#include <QDBusMessage>
#include <QObject>
#include <QStringList>
#include <optional>
#include <qqmlintegration.h>

// Who is signed in, for the Profile addon, and the ways out of the session, for the Session addon.
class UserSession : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString userName READ userName CONSTANT)
    // The full name in the system's account, or the user name without one.
    Q_PROPERTY(QString realName READ realName CONSTANT)
    Q_PROPERTY(QString hostName READ hostName CONSTANT)
    // The account's picture as a file: URL, or "".
    Q_PROPERTY(QString picture READ picture CONSTANT)
    // What this computer can do, of: lock, sleep, hibernate, switch, logout, restart, shutdown.
    Q_PROPERTY(QStringList actions MEMBER m_actions NOTIFY actionsChanged)

public:
    explicit UserSession(QObject *parent = nullptr);

    QString userName() const;
    QString realName() const;
    QString hostName() const;
    QString picture() const;

    // Does it at once: any question comes before.
    Q_INVOKABLE void run(const QString &action);

    struct Call {
        bool system = false;
        QDBusMessage message;
    };
    // The D-Bus call behind an action; nothing for an unknown one, or for switch without a seat.
    static std::optional<Call> call(const QString &action, const QString &seat);
    // The first of a home folder's and AccountsService's pictures that is there.
    static QString findPicture(const QString &home, const QString &accountPicture);

Q_SIGNALS:
    void actionsChanged();

private:
    void askLogind(const QString &method, const QString &action);
    QStringList m_actions;
};
