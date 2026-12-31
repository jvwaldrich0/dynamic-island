#pragma once

#include "filefinder.h"
#include "gameslink.h"

#include <QElapsedTimer>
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
    // Still looking: results may yet change. Not for long: an app that doesn't answer is no longer waited for.
    Q_PROPERTY(bool querying READ querying NOTIFY queryingChanged)
    // Best first: { key, runner, title, subtitle, category, icon, actions: [{ text, icon }], near }. What's
    // on show for a query keeps its place while more comes in. near: the name is what was typed, or begins so.
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    // Whose last games are found too, to be started, while the app doesn't answer KRunner by itself. May be null.
    Q_PROPERTY(GamesLink *games MEMBER m_games)
    // The apps used most, as Plasma keeps count: { key, title, icon }.
    Q_PROPERTY(QVariantList frequent READ frequent NOTIFY frequentChanged)
    // What was used last in the apps that tell (docs/protocol.md of Waldrich), the newest first, as in results.
    Q_PROPERTY(QVariantList recent READ recent NOTIFY recentChanged)
    // Whether they are asked.
    Q_PROPERTY(bool recents MEMBER m_recents)
    // Whether the home folder is looked through while Plasma's file index is off or still being built.
    Q_PROPERTY(bool files MEMBER m_files)
    // The island's own things that can be opened: [{ key, title, subtitle, icon, words }], words being more to find them by.
    Q_PROPERTY(QVariantList own MEMBER m_own)
    // Why what was searched for may be missing, or "": files without their index, or a command as root.
    Q_PROPERTY(QString note READ note NOTIFY noteChanged)

public:
    explicit AppSearch(QObject *parent = nullptr);
    ~AppSearch() override;

    QString query() const { return m_query; }
    void setQuery(const QString &query);
    bool querying() const;
    QVariantList results() const { return m_results; }
    QVariantList frequent() const { return m_frequent; }
    QVariantList recent() const { return m_recent; }
    QString note() const;

    // Before each use: loads the runners, reads which apps are used most and asks what was used last.
    Q_INVOKABLE void prepare();
    // Runs a result or something recent, or one of its actions when action isn't negative.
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

    // Those of the island's own whose title or words begin with the ones of the query.
    static QVariantList owned(const QVariantList &own, const QString &query);

    // The same for the games Waldrich Games says were played last, by name.
    static QVariantList games(const QVariantList &recent, const QString &query);

    // The apps with these ids ("org.kde.dolphin.desktop") that still exist and belong in a menu.
    static QVariantList apps(const QStringList &ids, int most);

    // For comparing: small letters without their marks.
    static QString plain(const QString &text);
    // Whether each of the words begins one in the text. Both plain.
    static bool begins(const QString &text, const QStringList &words);
    // Typed as a command: with an option, a path or something only a shell reads.
    static bool isCommand(const QString &query);
    // It would run as root, which is never offered.
    static bool wantsRoot(const QString &query);
    // The best first, with near.
    static QVariantList ranked(const QVariantList &results, const QString &query);
    // The same ones in the order they were in, and the new ones after them.
    static QVariantList settled(const QVariantList &shown, const QVariantList &results);

Q_SIGNALS:
    void queryChanged();
    void queryingChanged();
    void resultsChanged();
    void frequentChanged();
    void recentChanged();
    void noteChanged();
    // One of own was picked.
    void ownChosen(const QString &key);
    // A result that completes what's typed instead of opening something.
    void queryRequested(const QString &query);

private:
    void read();
    void askRecent();
    void askIndex();
    void findFiles();
    QVariantList foundFiles() const;
    void openRecent(const QVariantMap &one);
    void setRecent(const QVariantList &recent);

    KRunner::ResultsModel *m_model = nullptr;
    QTimer m_reading;
    // Results that wait for better ones are read again after this.
    QTimer m_holding;
    // While it runs, the search waits for all the runners.
    QTimer m_patience;
    // Something was searched for, and so the runners are loaded.
    bool m_loaded = false;
    QString m_query;
    QVariantList m_results;
    QVariantList m_frequent;
    // What Waldrich Markdown opened last, newest first; none without it.
    QStringList m_documents;
    FileFinder m_finder;
    bool m_files = true;
    // KRunner's file search is on, and what its index says of itself.
    bool m_wantsFiles = false;
    enum { Ready, Building, Off } m_index = Ready;
    // Since the last letter, and whether the runners have said anything since.
    QElapsedTimer m_since;
    bool m_fresh = false;
    // What m_results is for.
    QString m_shown;
    QVariantList m_own;
    QPointer<GamesLink> m_games;
    bool m_gamesAnswer = false;
    bool m_recents = true;
    QVariantList m_recent;
    // What has come in so far, how many apps haven't answered, and of which time they were asked.
    QVariantList m_coming;
    int m_waiting = 0;
    int m_round = 0;
};
