#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

class QDBusPendingCallWatcher;

// The passwords kept in Waldrich KeePass, over D-Bus. The app finds the entries and copies by itself: a
// password never comes here, only the names of the entries.
class VaultLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Installed, or running from somewhere else.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool running READ running NOTIFY changed)
    // Unlocked.
    Q_PROPERTY(bool open READ isOpen NOTIFY changed)
    // The person let other programs in, in the app's preferences.
    Q_PROPERTY(bool allowed READ allowed NOTIFY changed)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    // What is being looked for; without words, the entries are the last ones that were copied.
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY queryChanged)
    // [{id, title, username, place, code, password}]; the last two only say whether there is one.
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged)
    // The entries are still the ones of the words before.
    Q_PROPERTY(bool looking READ looking NOTIFY lookingChanged)
    // Seconds until the app clears what it copied, or 0.
    Q_PROPERTY(int left READ left NOTIFY leftChanged)

public:
    explicit VaultLink(QObject *parent = nullptr);
    // program: the app's file, empty when it isn't installed.
    VaultLink(const QString &program, QObject *parent);

    bool available() const { return m_running || !m_program.isEmpty(); }
    bool running() const { return m_running; }
    bool isOpen() const { return m_open; }
    bool allowed() const { return m_allowed; }
    QString name() const { return m_name; }
    QString query() const { return m_query; }
    void setQuery(const QString &query);
    QVariantList entries() const { return m_entries; }
    bool looking() const { return m_looking; }
    int left() const;

    // what: password, username or code. copied() follows.
    Q_INVOKABLE void copy(const QString &id, const QString &what);
    Q_INVOKABLE void lock();
    // The app's window, on one of its pages ("island" is where it lets the island in). Starts it if needed.
    Q_INVOKABLE void show(const QString &page = QString());

Q_SIGNALS:
    void changed();
    void queryChanged();
    void entriesChanged();
    void lookingChanged();
    void leftChanged();
    void copied(const QString &what, bool ok);
    // The app took what it had copied off the clipboard.
    void cleared();

private Q_SLOTS:
    void fetch();
    void onCleared();

private:
    QDBusPendingCallWatcher *call(const QString &method, const QVariantList &arguments = {});
    void search();
    void gone();
    void setEntries(const QVariantList &entries);
    void setLooking(bool looking);

    QString m_program;
    bool m_running = false;
    bool m_open = false;
    bool m_allowed = false;
    QString m_name;
    QString m_query;
    QVariantList m_entries;
    // Answers to a question older than the last one are dropped.
    int m_asked = 0;
    bool m_looking = false;
    int m_seconds = 0;
    QElapsedTimer m_since;
    QTimer m_tick;
};
