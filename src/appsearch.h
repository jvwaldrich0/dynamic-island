#pragma once

#include "contactslink.h"
#include "gameslink.h"

#include <QObject>
#include <QPointer>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

namespace KRunner
{
class ResultsModel;
}

// What the island's search finds. It asks KRunner's own runners, so it knows the same things (apps,
// sums, files, settings, windows) and follows what's chosen in System Settings → Search. Nothing is
// loaded until prepare() is called for the first time.
class AppSearch : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY queryChanged)
    // Still looking: results may yet change.
    Q_PROPERTY(bool querying READ querying NOTIFY queryingChanged)
    // Best first: { key, runner, title, subtitle, category, icon, actions: [{ text, icon }] }.
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    // Whose people are found too. May be null.
    Q_PROPERTY(ContactsLink *contacts READ contacts WRITE setContacts)
    // Whose last games are found too, to be started. May be null.
    Q_PROPERTY(GamesLink *games MEMBER m_games)
    // The apps used most, as Plasma keeps count: { key, title, icon }.
    Q_PROPERTY(QVariantList frequent READ frequent NOTIFY frequentChanged)

public:
    explicit AppSearch(QObject *parent = nullptr);
    ~AppSearch() override;

    QString query() const { return m_query; }
    void setQuery(const QString &query);
    bool querying() const;
    ContactsLink *contacts() const { return m_contacts; }
    void setContacts(ContactsLink *contacts);
    QVariantList results() const { return m_results; }
    QVariantList frequent() const { return m_frequent; }

    // Before each use: loads the runners and reads which apps are used most.
    Q_INVOKABLE void prepare();
    // Runs a result, or one of its actions when action isn't negative.
    Q_INVOKABLE void run(const QString &key, int action = -1);
    // Starts an app from frequent.
    Q_INVOKABLE void launch(const QString &key);
    // Forgets the last search, so the runners can let go of what they hold.
    Q_INVOKABLE void clear();
    Q_INVOKABLE void openSettings();

    // The first of these names the icon theme has, or "".
    Q_INVOKABLE static QString themeIcon(const QStringList &names);

    // Every app that belongs in a menu, as in frequent.
    Q_INVOKABLE static QVariantList installed();

    // The documents of this list whose name, or that of their folder, has every word of the query, in
    // the same order and as in results.
    static QVariantList documents(const QStringList &paths, const QString &query, int most);

    // The same for the games Waldrich Games says were played last, by name.
    static QVariantList games(const QVariantList &recent, const QString &query);

    // The apps with these ids ("org.kde.dolphin.desktop") that still exist and belong in a menu.
    static QVariantList apps(const QStringList &ids, int most);

Q_SIGNALS:
    void queryChanged();
    void queryingChanged();
    void resultsChanged();
    void frequentChanged();
    // A result that completes what's typed instead of opening something.
    void queryRequested(const QString &query);
    // The number or e-mail of somebody, chosen to be copied.
    void copyRequested(const QString &text);

private:
    void read();

    KRunner::ResultsModel *m_model = nullptr;
    QTimer m_reading;
    QString m_query;
    QVariantList m_results;
    QVariantList m_frequent;
    // What Waldrich Markdown opened last, newest first; none without it.
    QStringList m_documents;
    QPointer<ContactsLink> m_contacts;
    QPointer<GamesLink> m_games;
    // Who was found, and for which query.
    QVariantList m_people;
    QString m_peopleOf;
};
