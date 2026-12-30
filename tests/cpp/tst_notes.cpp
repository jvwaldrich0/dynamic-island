#include "notesstore.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

class TestNotes : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testWriteListsTitleAndPreview()
    {
        QTemporaryDir dir;
        NotesStore store(dir.path());
        const QString id = store.newId();
        QCOMPARE(store.notes().size(), 0);
        store.write(id, QStringLiteral("\nGroceries\n- eggs\n\n- coffee\n"));
        QCOMPARE(store.notes().size(), 1);
        const QVariantMap note = store.notes().at(0).toMap();
        QCOMPARE(note.value(QStringLiteral("id")).toString(), id);
        QCOMPARE(note.value(QStringLiteral("title")).toString(), QStringLiteral("Groceries"));
        QCOMPARE(note.value(QStringLiteral("preview")).toString(), QStringLiteral("- eggs - coffee"));
        QCOMPARE(store.read(id), QStringLiteral("\nGroceries\n- eggs\n\n- coffee\n"));
    }

    void testEmptyTextDeletesNote()
    {
        QTemporaryDir dir;
        NotesStore store(dir.path());
        const QString id = store.newId();
        store.write(id, QStringLiteral("x"));
        store.write(id, QStringLiteral("  \n"));
        QCOMPARE(store.notes().size(), 0);
        QVERIFY(QDir(dir.path()).entryList(QDir::Files).isEmpty());
    }

    void testNewestFirstAndIdsAreUnique()
    {
        QTemporaryDir dir;
        NotesStore store(dir.path());
        const QString a = store.newId();
        store.write(a, QStringLiteral("old"));
        const QString b = store.newId();
        QVERIFY(a != b);
        QTest::qWait(20);
        store.write(b, QStringLiteral("new"));
        QCOMPARE(store.notes().at(0).toMap().value(QStringLiteral("title")).toString(), QStringLiteral("new"));
    }

    void testSeesWhatOthersWrite()
    {
        QTemporaryDir dir;
        NotesStore store(dir.path());
        const QString id = store.newId();
        store.write(id, QStringLiteral("mine"));
        QFile file(dir.filePath(QStringLiteral("new"))); // the way editors save: a new file takes the place of the old
        QVERIFY(file.open(QIODevice::WriteOnly) && file.write("theirs") == 6);
        file.close();
        QCOMPARE(::rename(qPrintable(file.fileName()), qPrintable(dir.filePath(id + QStringLiteral(".txt")))), 0);
        QTRY_COMPARE(store.notes().at(0).toMap().value(QStringLiteral("title")).toString(), QStringLiteral("theirs"));
        QCOMPARE(store.read(id), QStringLiteral("theirs"));
    }

    void testOpensTheFileInWaldrichNotepad()
    {
        QTemporaryDir dir;
        QFile app(dir.filePath(QStringLiteral("waldrich-notepad")));
        QVERIFY(app.open(QIODevice::WriteOnly));
        app.write("#!/bin/sh\nprintf %s \"$1\" > \"$0.asked\"\n");
        app.close();
        app.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        const QByteArray path = qgetenv("PATH");
        qputenv("PATH", QFile::encodeName(dir.path()) + ':' + path);
        NotesStore store(dir.path() + QStringLiteral("/notes"));
        const QString id = store.newId();
        QVERIFY(NotesStore::canOpen());
        QVERIFY(!store.open(id)); // nothing was written yet
        QVERIFY(!store.open(QStringLiteral("../waldrich-notepad")));
        store.write(id, QStringLiteral("x"));
        QVERIFY(store.open(id));
        QFile asked(app.fileName() + QStringLiteral(".asked"));
        QTRY_VERIFY(asked.size() > 0);
        QVERIFY(asked.open(QIODevice::ReadOnly));
        QCOMPARE(QFile::decodeName(asked.readAll()), dir.path() + QStringLiteral("/notes/") + id + QStringLiteral(".txt"));
        qputenv("PATH", path);
    }

    void testRejectsPathsOutsideFolder()
    {
        QTemporaryDir dir;
        NotesStore store(dir.path() + QStringLiteral("/notes"));
        store.write(QStringLiteral("../escape"), QStringLiteral("x"));
        QVERIFY(!QFile::exists(dir.filePath(QStringLiteral("escape.txt"))));
        QCOMPARE(store.read(QStringLiteral("../escape")), QString());
    }
};

QTEST_GUILESS_MAIN(TestNotes)
#include "tst_notes.moc"
