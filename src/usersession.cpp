#include "usersession.h"

#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFileInfo>
#include <QSysInfo>
#include <QHash>
#include <QUrl>

#include <algorithm>
#include <pwd.h>
#include <unistd.h>

namespace
{
const QStringList kOrder{QStringLiteral("lock"),   QStringLiteral("sleep"),   QStringLiteral("hibernate"), QStringLiteral("switch"),
                         QStringLiteral("logout"), QStringLiteral("restart"), QStringLiteral("shutdown")};
const QString kLogind = QStringLiteral("org.freedesktop.login1");
}

UserSession::UserSession(QObject *parent)
    : QObject(parent)
    , m_actions{QStringLiteral("lock"), QStringLiteral("logout"), QStringLiteral("restart"), QStringLiteral("shutdown")}
{
    if (call(QStringLiteral("switch"), qEnvironmentVariable("XDG_SEAT_PATH")))
        m_actions.insert(1, QStringLiteral("switch"));
    askLogind(QStringLiteral("CanSuspend"), QStringLiteral("sleep"));
    askLogind(QStringLiteral("CanHibernate"), QStringLiteral("hibernate"));
}

void UserSession::askLogind(const QString &method, const QString &action)
{
    const auto question = QDBusMessage::createMethodCall(kLogind, QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"), method);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(question), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, action](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QString> reply = *w;
        // "inhibited" and "challenge" can still be asked for: an app holds it off for now, or it takes a password.
        if (reply.isError() || reply.value() == QLatin1String("no") || reply.value() == QLatin1String("na"))
            return;
        m_actions.append(action);
        std::sort(m_actions.begin(), m_actions.end(), [](const QString &a, const QString &b) { return kOrder.indexOf(a) < kOrder.indexOf(b); });
        Q_EMIT actionsChanged();
    });
}

QString UserSession::userName() const
{
    const passwd *user = getpwuid(getuid());
    return user ? QString::fromLocal8Bit(user->pw_name) : QString();
}

QString UserSession::realName() const
{
    const passwd *user = getpwuid(getuid());
    // The field can go on with an office and phone numbers, after commas.
    const QString name = user ? QString::fromLocal8Bit(user->pw_gecos).section(QLatin1Char(','), 0, 0).trimmed() : QString();
    return name.isEmpty() ? userName() : name;
}

QString UserSession::hostName() const { return QSysInfo::machineHostName(); }

QString UserSession::picture() const { return findPicture(QDir::homePath(), QStringLiteral("/var/lib/AccountsService/icons/") + userName()); }

QString UserSession::findPicture(const QString &home, const QString &accountPicture)
{
    for (const QString &path : {home + QStringLiteral("/.face"), home + QStringLiteral("/.face.icon"), accountPicture}) {
        const QFileInfo f(path);
        if (f.isFile() && f.isReadable())
            return QUrl::fromLocalFile(path).toString();
    }
    return {};
}

std::optional<UserSession::Call> UserSession::call(const QString &action, const QString &seat)
{
    // Plasma's own way out: apps get to ask about unsaved work.
    static const QHash<QString, QString> plasma{{QStringLiteral("logout"), QStringLiteral("logout")},
                                                {QStringLiteral("restart"), QStringLiteral("logoutAndReboot")},
                                                {QStringLiteral("shutdown"), QStringLiteral("logoutAndShutdown")}};
    if (const auto it = plasma.find(action); it != plasma.end())
        return Call{false, QDBusMessage::createMethodCall(QStringLiteral("org.kde.Shutdown"), QStringLiteral("/Shutdown"), QStringLiteral("org.kde.Shutdown"), *it)};
    if (action == QLatin1String("lock"))
        return Call{false, QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
                                                          QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("Lock"))};
    if (action == QLatin1String("sleep") || action == QLatin1String("hibernate")) {
        auto message = QDBusMessage::createMethodCall(kLogind, QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"),
                                                      action == QLatin1String("sleep") ? QStringLiteral("Suspend") : QStringLiteral("Hibernate"));
        message << true;
        return Call{true, message};
    }
    if (action == QLatin1String("switch") && seat.startsWith(QLatin1Char('/')))
        return Call{true, QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DisplayManager"), seat, QStringLiteral("org.freedesktop.DisplayManager.Seat"),
                                                         QStringLiteral("SwitchToGreeter"))};
    return {};
}

void UserSession::run(const QString &action)
{
    const auto c = call(action, qEnvironmentVariable("XDG_SEAT_PATH"));
    if (!c)
        return;
    (c->system ? QDBusConnection::systemBus() : QDBusConnection::sessionBus()).asyncCall(c->message);
}
