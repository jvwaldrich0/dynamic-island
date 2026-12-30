#include "notesstore.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>

// It installs in ~/.local/bin, which isn't always in the PATH of the session.
static QString notepad()
{
    const QString name = QStringLiteral("waldrich-notepad");
    const QString found = QStandardPaths::findExecutable(name);
    return found.isEmpty() ? QStandardPaths::findExecutable(name, {QDir::homePath() + QStringLiteral("/.local/bin")}) : found;
}

NotesStore::NotesStore(QObject *parent)
    : NotesStore(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/waldrich-island/notes"), parent)
{
}

NotesStore::NotesStore(const QString &directory, QObject *parent)
    : QObject(parent)
    , m_dir(directory)
{
    QDir().mkpath(m_dir);
    m_watcher.addPath(m_dir);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &NotesStore::scan);
    scan();
}

QString NotesStore::newId() const
{
    QString id = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss-zzz"));
    for (int n = 2; QFile::exists(pathFor(id)); ++n)
        id = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss-zzz-")) + QString::number(n);
    return id;
}

QString NotesStore::pathFor(const QString &id) const
{
    static const QRegularExpression safe(QStringLiteral("^[0-9-]+$"));
    return safe.match(id).hasMatch() ? m_dir + QLatin1Char('/') + id + QStringLiteral(".txt") : QString();
}

QString NotesStore::read(const QString &id) const
{
    QFile file(pathFor(id));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromUtf8(file.readAll());
}

void NotesStore::write(const QString &id, const QString &text)
{
    const QString path = pathFor(id);
    if (path.isEmpty())
        return;
    if (text.trimmed().isEmpty()) {
        QFile::remove(path);
    } else {
        QSaveFile file(path); // whole or not at all, also for who has it open
        if (!file.open(QIODevice::WriteOnly))
            return;
        file.write(text.toUtf8());
        file.commit();
    }
    scan();
}

bool NotesStore::canOpen()
{
    return !notepad().isEmpty();
}

bool NotesStore::open(const QString &id) const
{
    const QString path = pathFor(id);
    return QFile::exists(path) && canOpen() && QProcess::startDetached(notepad(), {path});
}

void NotesStore::scan()
{
    QList<QVariantMap> found;
    const QFileInfoList files = QDir(m_dir).entryInfoList({QStringLiteral("*.txt")}, QDir::Files);
    for (const QFileInfo &info : files) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        QStringList lines = QString::fromUtf8(file.readAll()).split(QLatin1Char('\n'));
        for (QString &line : lines)
            line = line.trimmed();
        lines.removeAll(QString());
        QVariantMap note;
        note[QStringLiteral("id")] = info.completeBaseName();
        note[QStringLiteral("title")] = lines.value(0);
        note[QStringLiteral("preview")] = lines.mid(1).join(QLatin1Char(' '));
        note[QStringLiteral("modified")] = info.lastModified().toMSecsSinceEpoch();
        found.append(note);
    }
    std::sort(found.begin(), found.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return a.value(QStringLiteral("modified")).toLongLong() > b.value(QStringLiteral("modified")).toLongLong();
    });
    m_notes.clear();
    for (const QVariantMap &note : found)
        m_notes.append(note);
    Q_EMIT notesChanged();
}
