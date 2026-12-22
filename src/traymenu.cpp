#include "traymenu.h"

#include <QActionGroup>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QIcon>
#include <QPixmap>
#include <QWindow>

namespace
{
const QString kMenu = QStringLiteral("com.canonical.dbusmenu");
// An app that doesn't answer mustn't leave a click hanging.
constexpr int kTimeout = 3000;
}

QDBusArgument &operator<<(QDBusArgument &arg, const TrayMenuItem &item)
{
    arg.beginStructure();
    arg << item.id << item.props;
    arg.beginArray(qMetaTypeId<QDBusVariant>());
    for (const TrayMenuItem &child : item.children)
        arg << QDBusVariant(QVariant::fromValue(child));
    arg.endArray();
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, TrayMenuItem &item)
{
    arg.beginStructure();
    arg >> item.id >> item.props;
    item.children.clear();
    arg.beginArray();
    while (!arg.atEnd()) {
        QDBusVariant child;
        arg >> child;
        item.children << qdbus_cast<TrayMenuItem>(child.variant());
    }
    arg.endArray();
    arg.endStructure();
    return arg;
}

TrayMenu::TrayMenu(const QString &service, const QString &path)
    : m_service(service)
    , m_path(path)
{
    qDBusRegisterMetaType<TrayMenuItem>();
}

QString TrayMenu::label(const QString &text)
{
    QString out;
    for (qsizetype i = 0; i < text.size(); ++i) {
        if (text[i] == QLatin1Char('&')) {
            out += QStringLiteral("&&");
        } else if (text[i] == QLatin1Char('_') && i + 1 < text.size()) {
            // "__" is a real underscore.
            out += text[i + 1] == QLatin1Char('_') ? QLatin1Char('_') : QLatin1Char('&');
            if (text[i + 1] == QLatin1Char('_'))
                ++i;
        } else {
            out += text[i];
        }
    }
    return out;
}

void TrayMenu::fill(QMenu *menu, const TrayMenuItem &item)
{
    menu->clear();
    QActionGroup *radios = nullptr;
    for (const TrayMenuItem &child : item.children) {
        const QVariantMap &p = child.props;
        if (!p.value(QStringLiteral("visible"), true).toBool())
            continue;
        if (p.value(QStringLiteral("type")).toString() == QLatin1String("separator")) {
            menu->addSeparator();
            radios = nullptr;
            continue;
        }
        const QString text = label(p.value(QStringLiteral("label")).toString());
        QAction *action;
        if (!child.children.isEmpty() || p.value(QStringLiteral("children-display")).toString() == QLatin1String("submenu")) {
            QMenu *sub = menu->addMenu(text);
            fill(sub, child);
            // Some apps only fill in a submenu when it's about to open.
            connect(sub, &QMenu::aboutToShow, this, [this, sub, id = child.id] {
                aboutToShow(id, [this, sub, id](bool stale) {
                    if (stale || sub->isEmpty())
                        layout(id, [this, sub](const TrayMenuItem &fresh) { fill(sub, fresh); });
                });
            });
            action = sub->menuAction();
        } else {
            action = menu->addAction(text);
            connect(action, &QAction::triggered, this, [this, id = child.id] {
                tell(id, QStringLiteral("clicked"));
                Q_EMIT picked(id);
            });
        }
        action->setEnabled(p.value(QStringLiteral("enabled"), true).toBool());
        const QString toggle = p.value(QStringLiteral("toggle-type")).toString();
        if (!toggle.isEmpty()) {
            action->setCheckable(true);
            action->setChecked(p.value(QStringLiteral("toggle-state")).toInt() == 1);
            if (toggle == QLatin1String("radio")) {
                if (!radios)
                    radios = new QActionGroup(menu);
                radios->addAction(action);
            }
        }
        const QString name = p.value(QStringLiteral("icon-name")).toString();
        QPixmap picture;
        if (!name.isEmpty())
            action->setIcon(QIcon::fromTheme(name));
        else if (picture.loadFromData(p.value(QStringLiteral("icon-data")).toByteArray()))
            action->setIcon(picture);
    }
}

void TrayMenu::layout(int id, std::function<void(const TrayMenuItem &)> done)
{
    QDBusMessage get = QDBusMessage::createMethodCall(m_service, m_path, kMenu, QStringLiteral("GetLayout"));
    get << id << -1 << QStringList();
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(get, kTimeout), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [watch, done] {
        watch->deleteLater();
        const QDBusPendingReply<uint, TrayMenuItem> reply = *watch;
        done(reply.isValid() ? reply.argumentAt<1>() : TrayMenuItem());
    });
}

void TrayMenu::aboutToShow(int id, std::function<void(bool)> done)
{
    QDBusMessage ask = QDBusMessage::createMethodCall(m_service, m_path, kMenu, QStringLiteral("AboutToShow"));
    ask << id;
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(ask, kTimeout), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [watch, done] {
        watch->deleteLater();
        const QDBusPendingReply<bool> reply = *watch;
        done(reply.isValid() && reply.value());
    });
}

void TrayMenu::tell(int id, const QString &type)
{
    QDBusMessage message = QDBusMessage::createMethodCall(m_service, m_path, kMenu, QStringLiteral("Event"));
    message << id << type << QVariant::fromValue(QDBusVariant(0)) << uint(QDateTime::currentSecsSinceEpoch());
    QDBusConnection::sessionBus().asyncCall(message);
}

void TrayMenu::open(QWindow *parent, const QPoint &position)
{
    // triggered comes after aboutToHide, so the menu has to outlive its own closing.
    connect(this, &QMenu::aboutToHide, this, [this] {
        tell(0, QStringLiteral("closed"));
        QTimer::singleShot(1000, this, &QObject::deleteLater);
    });
    aboutToShow(0, [this, window = QPointer<QWindow>(parent), position](bool) {
        layout(0, [this, window, position](const TrayMenuItem &root) {
            fill(this, root);
            if (isEmpty() || !window) {
                deleteLater();
                return;
            }
            tell(0, QStringLiteral("opened"));
            // Wayland places a menu by the window it belongs to.
            winId();
            windowHandle()->setTransientParent(window);
            popup(position);
        });
    });
}
