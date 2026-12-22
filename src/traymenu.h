#pragma once

#include <QDBusArgument>
#include <QMenu>
#include <QPointer>
#include <QTimer>
#include <QVariantMap>

#include <functional>

// One entry of a menu an app publishes on the bus (com.canonical.dbusmenu), with its submenu.
struct TrayMenuItem {
    int id = 0;
    QVariantMap props;
    QList<TrayMenuItem> children;
};
Q_DECLARE_METATYPE(TrayMenuItem)
QDBusArgument &operator<<(QDBusArgument &arg, const TrayMenuItem &item);
const QDBusArgument &operator>>(const QDBusArgument &arg, TrayMenuItem &item);

// A tray icon's menu. Asks the app for its entries, shows them, and tells the app what was picked.
class TrayMenu : public QMenu
{
    Q_OBJECT

public:
    TrayMenu(const QString &service, const QString &path);

    // Shows the menu once the app has answered, and deletes itself when it closes.
    void open(QWindow *parent, const QPoint &position);
    // The label with Qt's "&" for the underlined letter instead of the menu's "_".
    static QString label(const QString &text);
    // Fills menu with item's children; also used by the tests.
    void fill(QMenu *menu, const TrayMenuItem &item);

Q_SIGNALS:
    void picked(int id);

private:
    void layout(int id, std::function<void(const TrayMenuItem &)> done);
    void aboutToShow(int id, std::function<void(bool)> done);
    void tell(int id, const QString &type);
    QString m_service;
    QString m_path;
};
