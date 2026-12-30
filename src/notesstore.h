#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

// One plain text file per note in ~/.local/share/waldrich-island/notes. Other programs may change them too.
class NotesStore : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QVariantList notes READ notes NOTIFY notesChanged)

public:
    explicit NotesStore(QObject *parent = nullptr);
    explicit NotesStore(const QString &directory, QObject *parent = nullptr);

    // Newest first: {id, title, preview, modified (ms)}.
    QVariantList notes() const { return m_notes; }

    // The note file only appears once something is written to it.
    Q_INVOKABLE QString newId() const;
    Q_INVOKABLE QString read(const QString &id) const;
    // Blank text deletes the note.
    Q_INVOKABLE void write(const QString &id, const QString &text);

    // Waldrich Notepad opens the file of the note itself, so there is only one of it.
    Q_INVOKABLE static bool canOpen();
    Q_INVOKABLE bool open(const QString &id) const;

Q_SIGNALS:
    void notesChanged();

private:
    QString pathFor(const QString &id) const;
    void scan();

    QString m_dir;
    QVariantList m_notes;
    QFileSystemWatcher m_watcher;
};
