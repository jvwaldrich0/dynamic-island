#pragma once

#include "traymenu.h"

#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

// The menu bar of the app in front (File, Edit, …), for the Global menu addon. Apps publish it on the
// bus with the protocol tray icons use (com.canonical.dbusmenu) once something says it shows them.
class AppMenu : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Tells Plasma that menus are shown here, so apps publish theirs.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // The titles: entries() of the menu bar itself.
    Q_PROPERTY(QVariantList menus READ menus NOTIFY menusChanged)

public:
    explicit AppMenu(QObject *parent = nullptr);
    ~AppMenu() override;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    QVariantList menus() const { return m_menus; }

    // Reads this menu bar from now on; "" for none.
    Q_INVOKABLE void follow(const QString &service, const QString &path);
    // Asks for a menu's entries, which come with loaded(). opening lets the app fill it in first.
    Q_INVOKABLE void load(int id, bool opening = true);
    Q_INVOKABLE void pick(int id);
    // The menu isn't on screen any more.
    Q_INVOKABLE void shut(int id);

    // { id, text, enabled, separator, submenu, toggle, on, icon, shortcut } for each visible entry.
    static QVariantList entries(const TrayMenuItem &menu);
    // "Ctrl+Shift+S" out of the protocol's [["Control", "Shift", "S"]].
    static QString shortcut(const QVariant &value);

Q_SIGNALS:
    void enabledChanged();
    void menusChanged();
    void loaded(int id, const QVariantList &entries);
    // The app changed something in its menus.
    void stale();

private Q_SLOTS:
    void changed();

private:
    void listen(bool on);
    void layout(int id);
    void tell(int id, const QString &type);

    bool m_enabled = false;
    QString m_service;
    QString m_path;
    QVariantList m_menus;
    QTimer m_refresh;
    // Answers from the app followed before are dropped.
    int m_turn = 0;
};
