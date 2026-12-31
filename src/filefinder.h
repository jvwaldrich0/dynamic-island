#pragma once

#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <atomic>
#include <memory>

// Files and folders by name, straight from the home folder, for when Plasma's index has none to give. It
// looks once, nearest folders first, for a limited time and depth, and remembers the names until clear().
// Hidden folders, links and anything on the network are left out, and so is what the index leaves out.
class FileFinder : public QObject
{
    Q_OBJECT

public:
    static constexpr int kDepth = 8;
    static constexpr int kMost = 100000;
    static constexpr int kMs = 1500;

    struct Entry {
        QString path;
        // The name for comparing: AppSearch::plain().
        QString plain;
        bool folder = false;
        int depth = 0;
    };
    struct Limits {
        int depth = kDepth;
        int most = kMost;
        int ms = kMs;
    };

    explicit FileFinder(QObject *parent = nullptr);
    ~FileFinder() override;

    // Begins to look, unless it has already.
    void start(const QString &home, const QStringList &excluded = {}) { start(home, excluded, Limits()); }
    void start(const QString &home, const QStringList &excluded, const Limits &limits);
    // Stops and forgets.
    void clear();
    bool looking() const { return m_looking; }
    // There was more than it had time for.
    bool cut() const { return m_cut; }
    // The best ones so far with every word of the query in their name.
    QList<Entry> match(const QString &query, int most) const;

    // The mounted folders that aren't on a disk of this computer, from /proc/self/mountinfo.
    static QStringList remote(const QByteArray &mountinfo);
    // Whether a folder is one of these or in one.
    static bool in(const QStringList &folders, const QString &path);

Q_SIGNALS:
    // More was found, or it's over.
    void changed();

private:
    void take(int round, const QList<Entry> &found, bool over, bool cut);

    std::shared_ptr<std::atomic_bool> m_stop;
    QList<Entry> m_entries;
    int m_round = 0;
    bool m_started = false;
    bool m_looking = false;
    bool m_cut = false;
};
