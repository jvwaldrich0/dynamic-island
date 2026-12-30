#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <qqmlintegration.h>

class QDBusPendingCallWatcher;

// The To-Do list, kept in ~/.local/share/waldrich-island/todo.json in the order tasks were added.
// With Waldrich Tasks installed it is the tasks that are due today or overdue there, over D-Bus.
class TodoStore : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // [{id, text, done, created (ms)}], and from the app also what its Today() lists.
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    // The first task not yet done, or an empty map: what the idle pill shows.
    Q_PROPERTY(QVariantMap nextOpen READ nextOpen NOTIFY itemsChanged)
    Q_PROPERTY(int openCount READ openCount NOTIFY itemsChanged)
    // The items are the app's: they have a list, an hour and so on, and show() works.
    Q_PROPERTY(bool linked READ linked NOTIFY itemsChanged)

public:
    explicit TodoStore(QObject *parent = nullptr);
    // app: the D-Bus name of the to-do app; without one the list is only the file.
    explicit TodoStore(const QString &file, QObject *parent = nullptr, const QString &app = QString());

    QVariantList items() const { return m_items; }
    QVariantMap nextOpen() const;
    int openCount() const;
    bool linked() const { return m_remote; }

    // Blank text adds nothing and returns an empty id.
    Q_INVOKABLE QString add(const QString &text);
    Q_INVOKABLE void setDone(const QString &id, bool done);
    // {item, index} of the removed task, for undo; empty when there was none.
    Q_INVOKABLE QVariantMap remove(const QString &id);
    // Puts a removed task back where it was.
    Q_INVOKABLE void restore(const QVariantMap &removed);
    Q_INVOKABLE void clearDone();
    // Opens the task in the app.
    Q_INVOKABLE void show(const QString &id);
    // Tasks from the first To-Do version, kept as JSON ([{text, done}]) in QSettings; returns how many.
    Q_INVOKABLE int importJson(const QString &json);
    // Moves the first version's list over once: it sat in QSettings' default file, which (with no
    // organisation name set) is ~/.config/Unknown Organization/waldrich-island.conf. Only an empty
    // store takes it; the old entry is removed either way. Returns how many tasks came over.
    Q_INVOKABLE int importLegacy(const QString &path = QString());
    static QString legacyPath();

Q_SIGNALS:
    void itemsChanged();

private Q_SLOTS:
    void fetch();

private:
    // Whether the app is there, running or able to be started.
    bool appInstalled() const;
    QDBusPendingCallWatcher *call(const QString &method, const QVariantList &arguments = {});
    void moveToApp();
    void load();
    void save();
    QString newId() const;
    int indexOf(const QString &id) const;

    QString m_file;
    QString m_app;
    bool m_remote = false; // m_items are the app's
    QVariantList m_items;
};
