#include "filefinder.h"

#include "appsearch.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QPointer>
#include <QRegularExpression>
#include <QSet>
#include <QThreadPool>
#include <algorithm>
#include <dirent.h>
#include <fcntl.h>
#include <queue>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
// Kept on this computer. Any other kind may be slow, or not answer at all.
const QSet<QByteArray> kLocal{"ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "bcachefs", "zfs", "jfs", "reiserfs", "vfat", "exfat", "ntfs", "ntfs3", "tmpfs", "overlay", "ecryptfs"};
// Made by programs, thousands at a time.
const QSet<QByteArray> kSkipped{"node_modules", "__pycache__"};
constexpr int kBatchMs = 100;

QString unescaped(const QByteArray &path)
{
    QByteArray out;
    for (qsizetype i = 0; i < path.size(); ++i) {
        if (path[i] == '\\' && i + 3 < path.size()) {
            out += char(path.mid(i + 1, 3).toInt(nullptr, 8));
            i += 3;
        } else {
            out += path[i];
        }
    }
    return QFile::decodeName(out);
}
}

FileFinder::FileFinder(QObject *parent)
    : QObject(parent)
{
}

FileFinder::~FileFinder()
{
    if (m_stop)
        *m_stop = true;
}

QStringList FileFinder::remote(const QByteArray &mountinfo)
{
    QStringList out;
    for (const QByteArray &line : mountinfo.split('\n')) {
        // "36 35 98:0 /root /where options … - type source options"
        const qsizetype dash = line.indexOf(" - ");
        const QList<QByteArray> first = line.left(dash).split(' ');
        if (dash < 0 || first.size() < 5)
            continue;
        const QString where = unescaped(first[4]);
        if (!kLocal.contains(line.mid(dash + 3).split(' ').first()))
            out << where;
        else
            out.removeAll(where); // a later one is on top
    }
    return out;
}

bool FileFinder::in(const QStringList &folders, const QString &path)
{
    return std::any_of(folders.begin(), folders.end(), [&path](const QString &folder) { return path == folder || path.startsWith(folder.endsWith(u'/') ? folder : folder + u'/'); });
}

void FileFinder::start(const QString &home, const QStringList &excluded, const Limits &limits)
{
    if (m_started)
        return;
    m_started = m_looking = true;
    m_stop = std::make_shared<std::atomic_bool>(false);
    const auto tell = [self = QPointer(this), round = ++m_round, stop = m_stop](const QList<Entry> &found, bool over, bool cut) {
        // Another thread may only look at it while it can't go away: the application is asked to pass it on.
        QMetaObject::invokeMethod(QCoreApplication::instance(), [=] {
            if (self && !*stop)
                self->take(round, found, over, cut);
        });
    };
    QThreadPool::globalInstance()->start([home, excluded, limits, stop = m_stop, tell] {
        QFile mounts(u"/proc/self/mountinfo"_s);
        // Known before any folder is touched: asking a server that's gone about its folder would wait for it.
        const QStringList away = mounts.open(QIODevice::ReadOnly) ? remote(mounts.readAll()) : QStringList();
        // The last mount above the home folder decides, and "/" itself can be of a kind of its own.
        const QStringList left = QStringList(excluded) << away.filter(QRegularExpression(u"^"_s + QRegularExpression::escape(home) + u"(/|$)"_s));
        struct Folder {
            QByteArray path;
            int depth;
        };
        std::queue<Folder> next;
        if (!in(left, home))
            next.push({QFile::encodeName(home), 0});
        QElapsedTimer time, since;
        time.start();
        since.start();
        QList<Entry> found;
        int count = 0;
        bool cut = false;
        while (!next.empty() && !cut && !*stop) {
            const Folder folder = next.front();
            next.pop();
            const int fd = open(folder.path.constData(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
            DIR *dir = fd < 0 ? nullptr : fdopendir(fd);
            if (!dir) {
                if (fd >= 0)
                    close(fd);
                continue;
            }
            while (const dirent *one = readdir(dir)) {
                if (*stop || time.elapsed() > limits.ms || count >= limits.most) {
                    cut = true;
                    break;
                }
                if (one->d_name[0] == '.' || (one->d_type != DT_DIR && one->d_type != DT_REG))
                    continue;
                const QByteArray path = folder.path + '/' + one->d_name;
                const QString name = QFile::decodeName(one->d_name);
                const bool isFolder = one->d_type == DT_DIR;
                const QString whole = QFile::decodeName(path);
                if (isFolder && in(left, whole))
                    continue;
                found << Entry{whole, AppSearch::plain(name), isFolder, folder.depth};
                ++count;
                if (isFolder && !kSkipped.contains(one->d_name)) {
                    if (folder.depth + 1 < limits.depth)
                        next.push({path, folder.depth + 1});
                }
            }
            closedir(dir);
            if (since.elapsed() > kBatchMs && !found.isEmpty()) {
                tell(std::exchange(found, {}), false, false);
                since.restart();
            }
        }
        tell(found, true, cut);
    });
}

void FileFinder::take(int round, const QList<Entry> &found, bool over, bool cut)
{
    if (round != m_round)
        return;
    m_entries += found;
    m_looking = !over;
    m_cut = cut;
    Q_EMIT changed();
}

void FileFinder::clear()
{
    if (m_stop)
        *m_stop = true;
    ++m_round;
    m_started = m_looking = m_cut = false;
    m_entries = {};
}

QList<FileFinder::Entry> FileFinder::match(const QString &query, int most) const
{
    const QString typed = AppSearch::plain(query).simplified();
    const QStringList words = typed.split(u' ', Qt::SkipEmptyParts);
    if (typed.size() < 2)
        return {};
    // By how well the name fits, then the nearest.
    QList<std::pair<int, const Entry *>> fits;
    for (const Entry &one : m_entries) {
        if (!std::all_of(words.begin(), words.end(), [&one](const QString &word) { return one.plain.contains(word); }))
            continue;
        const int off = one.plain == typed ? 0 : one.plain.startsWith(typed) ? 1 : AppSearch::begins(one.plain, words) ? 2 : 3;
        fits << std::pair(off * 100 + one.depth, &one);
    }
    const auto end = fits.begin() + qMin<qsizetype>(most, fits.size());
    std::partial_sort(fits.begin(), end, fits.end(), [](const auto &a, const auto &b) { return a.first != b.first ? a.first < b.first : a.second->path < b.second->path; });
    QList<Entry> out;
    for (auto it = fits.begin(); it != end; ++it)
        out << *it->second;
    return out;
}
