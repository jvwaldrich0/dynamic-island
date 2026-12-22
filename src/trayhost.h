#pragma once

#include <QDBusArgument>
#include <QHash>
#include <QIcon>
#include <QObject>
#include <QPointer>
#include <QPoint>
#include <QTimer>
#include <QVariantList>
#include <QWindow>
#include <qqmlintegration.h>

#include <functional>

// One image of a StatusNotifierItem's icon: ARGB32 in network byte order.
struct TrayPixmap {
    int width = 0;
    int height = 0;
    QByteArray data;
};
using TrayPixmaps = QList<TrayPixmap>;
Q_DECLARE_METATYPE(TrayPixmap)
Q_DECLARE_METATYPE(TrayPixmaps)

// An app's tray icon on the bus.
class TrayItem : public QObject
{
    Q_OBJECT

public:
    // address is "service/object/path", or just "service", as the watcher lists it.
    explicit TrayItem(const QString &address, QObject *parent = nullptr);

    static QPair<QString, QString> splitAddress(const QString &address);
    static QIcon iconFrom(const TrayPixmaps &pixmaps);
    // The file for an icon an app ships in a folder of its own, "" when there is none.
    static QString iconFile(const QString &themePath, const QString &name);
    // { key, id, title, status, iconName, icon, menuOnly } from the item's own properties.
    // Whether a picture is drawn in one grey, black or white: a sign made for a bar of the other
    // brightness, which would vanish on the island if it kept its colour.
    static bool isGlyph(const QImage &picture);
    static QVariantMap describe(const QString &address, const QVariantMap &props);

    QString address() const { return m_address; }
    QVariantMap description() const { return m_description; }
    bool ready() const { return !m_description.isEmpty(); }
    QString menuPath() const;
    QString service() const { return m_service; }
    // Calls a method that takes a position; failed runs when the app doesn't have it.
    void call(const QString &method, const QVariantList &args, std::function<void()> failed = {});

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void refreshSoon() { m_refresh.start(); }

private:
    void refresh();
    QString m_address;
    QString m_service;
    QString m_path;
    QVariantMap m_props;
    QVariantMap m_description;
    QTimer m_refresh;
};

// The apps' tray icons, for the System tray addon. Plasma's own tray keeps working beside it: any
// number of hosts can show the same icons.
class TrayHost : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // Off, it isn't on the bus at all.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // TrayItem::describe() of each, by title.
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)

public:
    explicit TrayHost(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantList items() const { return m_items; }

    // position is where a menu opens, in the window.
    Q_INVOKABLE void activate(const QString &key, QWindow *window, const QPointF &position);
    Q_INVOKABLE void secondaryActivate(const QString &key, QWindow *window, const QPointF &position);
    Q_INVOKABLE void openMenu(const QString &key, QWindow *window, const QPointF &position);
    Q_INVOKABLE void scroll(const QString &key, int delta);

Q_SIGNALS:
    void enabledChanged();
    void itemsChanged();

private Q_SLOTS:
    void add(const QString &address);
    void remove(const QString &address);

private:
    void connectWatcher();
    void clear();
    void rebuild();
    bool m_enabled = false;
    QString m_hostName;
    QHash<QString, TrayItem *> m_byAddress;
    QVariantList m_items;
    QTimer m_rebuild;
};
