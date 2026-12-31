#include "imagetext.h"

#include <QDir>
#include <QFile>
#include <QPainter>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

class Tested : public ImageText
{
public:
    QImage copied;
    QList<QUrl> files;

protected:
    QImage copiedImage() const override { return copied; }
    QList<QUrl> copiedFiles() const override { return files; }
};

// Made-up programs in place of Tesseract and Spectacle, that note how they were called.
class TestImageText : public QObject
{
    Q_OBJECT

    QTemporaryDir m_home;
    QByteArray m_path;

    QString at(const char *name) const { return m_home.filePath(QString::fromLatin1(name)); }
    QByteArray noted(const char *name) const
    {
        QFile file(at(name));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    }
    void program(const char *name, const QByteArray &body)
    {
        QFile file(at("bin/") + QString::fromLatin1(name));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        file.write("#!/bin/sh\nH='" + m_home.path().toUtf8() + "'\n" + body);
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }
    void tesseract(const QByteArray &reads = "cat >$H/image\nprintf 'Hello\\nthere\\n\\f'\n")
    {
        program("tesseract", "if [ \"$1\" = --list-langs ]; then printf 'List of available languages in \"/x/\" (4):\\neng\\nosd\\npor\\nchi_sim\\n'; exit; fi\n"
                             "echo \"$@\" >$H/args\n" + reads);
    }
    // The region is the last argument's file.
    void spectacle(const QByteArray &body) { program("spectacle", "for f; do :; done\necho \"$@\" >$H/shot\nls -ld \"$(dirname \"$f\")\" >$H/folder\necho $$ >$H/pid\n" + body); }
    QStringList left() const { return QDir(at("run")).entryList(QDir::AllEntries | QDir::Hidden | QDir::NoDotAndDotDot); }
    static QImage picture(int width = 60)
    {
        QImage image(width, 20, QImage::Format_ARGB32);
        image.fill(Qt::transparent);
        QPainter(&image).fillRect(5, 5, 10, 10, Qt::black);
        return image;
    }
    std::unique_ptr<Tested> make() const
    {
        auto it = std::make_unique<Tested>();
        QSignalSpy looked(it.get(), &ImageText::looked);
        if (it->missing().isEmpty())
            looked.wait(3000);
        return it;
    }

private Q_SLOTS:
    void initTestCase()
    {
        QDir(m_home.path()).mkdir(u"bin"_s);
        QDir(m_home.path()).mkdir(u"run"_s);
        QFile::setPermissions(at("run"), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        qputenv("XDG_RUNTIME_DIR", at("run").toUtf8());
        m_path = qgetenv("PATH");
        QVERIFY(picture().save(at("region.png")));
    }
    void init()
    {
        // Only the made-up ones, and what the scripts use.
        qputenv("PATH", at("bin").toUtf8());
        for (const auto &tool : {"cat", "ls", "dirname", "cp", "sleep"})
            if (!QFile::exists(at("bin/") + QString::fromLatin1(tool)))
                QFile::link(u"/usr/bin/"_s + QString::fromLatin1(tool), at("bin/") + QString::fromLatin1(tool));
        for (const char *name : {"bin/tesseract", "bin/spectacle", "image", "args", "shot", "pid"})
            QFile::remove(at(name));
    }
    // Nothing of a picture stays behind, whatever happened.
    void cleanup()
    {
        qputenv("PATH", m_path);
        QCOMPARE(left(), QStringList());
    }

    void languages()
    {
        QCOMPARE(ImageText::readLanguages("List of available languages in \"/usr/share/tessdata/\" (3):\nafr\nosd\nscript/Latin\n"), QStringList({u"afr"_s, u"script/Latin"_s}));
        QCOMPARE(ImageText::readLanguages("Error opening data file\n"), QStringList());
        QCOMPARE(ImageText::usual({u"eng"_s, u"por"_s, u"deu"_s}, u"pt_BR"_s), QStringList({u"por"_s, u"eng"_s}));
        QCOMPARE(ImageText::usual({u"afr"_s, u"fra"_s}, u"pt_BR"_s), QStringList{u"afr"_s});
        QCOMPARE(ImageText::usual({}, u"pt_BR"_s), QStringList());
        QCOMPARE(ImageText::languageName(u"por"_s), u"Portuguese"_s);
        QCOMPARE(ImageText::languageName(u"chi_sim"_s), u"Chinese (sim)"_s);
        QCOMPARE(ImageText::languageName(u"xyzzy"_s), u"xyzzy"_s);
        tesseract();
        const auto it = make();
        QCOMPARE(it->missing(), QString());
        QCOMPARE(it->languages().size(), 3);
        it->setProperty("chosen", QStringList({u"por"_s, u"gone"_s}));
        QCOMPARE(it->reads(), QStringList{u"Portuguese"_s});
    }
    void whatIsMissing()
    {
        auto it = make();
        QVERIFY(it->missing().contains("tesseract"_L1));
        QSignalSpy failed(it.get(), &ImageText::failed);
        it->fromScreen();
        it->fromClipboard();
        it->fromFile(QUrl::fromLocalFile(at("region.png")));
        QCOMPARE(failed.count(), 3);
        program("tesseract", "echo 'List of available languages (1):'\necho osd\n");
        it->look();
        QTRY_VERIFY(it->missing().contains("tesseract-data-eng"_L1));
        tesseract();
        it->look();
        QTRY_COMPARE(it->missing(), QString());
        it->fromScreen();
        QVERIFY(failed.last().value(0).toString().contains("Spectacle"_L1));
    }
    void fromAFile()
    {
        tesseract();
        const auto it = make();
        it->setProperty("chosen", QStringList({u"por"_s, u"eng"_s}));
        QSignalSpy read(it.get(), &ImageText::read), failed(it.get(), &ImageText::failed);
        it->fromFile(QUrl::fromLocalFile(at("region.png")));
        QCOMPARE(it->state(), u"reading"_s);
        QTRY_COMPARE(read.count(), 1);
        QCOMPARE(read.value(0).value(0).toString(), u"Hello\nthere"_s);
        QCOMPARE(it->state(), QString());
        // No name of a file on the command line; the picture through the pipe, larger and on white.
        QCOMPARE(noted("args").trimmed(), QByteArray("stdin stdout -l por+eng"));
        const QImage got = QImage::fromData(noted("image"));
        QCOMPARE(got.size(), QSize(180, 60));
        QCOMPARE(qGray(got.pixel(170, 50)), 255);
        QVERIFY(qGray(got.pixel(30, 30)) < 20);

        QFile text(at("note.png"));
        QVERIFY(text.open(QIODevice::WriteOnly));
        text.write("not a picture");
        text.close();
        it->fromFile(QUrl::fromLocalFile(text.fileName()));
        QTRY_COMPARE(failed.count(), 1);
        QVERIFY(failed.value(0).value(0).toString().startsWith("note.png isn't"_L1));
        it->fromFile(QUrl(u"https://example.com/a.png"_s));
        QCOMPARE(failed.count(), 2);
        QCOMPARE(it->state(), QString());
    }
    void fromTheClipboard()
    {
        tesseract();
        const auto it = make();
        QSignalSpy read(it.get(), &ImageText::read), failed(it.get(), &ImageText::failed);
        it->fromClipboard();
        QVERIFY(failed.value(0).value(0).toString().contains("no picture"_L1));
        it->copied = picture();
        it->fromClipboard();
        QTRY_COMPARE(read.count(), 1);
        it->copied = {};
        it->files = {QUrl::fromLocalFile(at("region.png"))};
        it->fromClipboard();
        QTRY_COMPARE(read.count(), 2);
    }
    void fromTheScreen()
    {
        tesseract();
        spectacle("cp $H/region.png \"$f\"\n");
        const auto it = make();
        QSignalSpy hiding(it.get(), &ImageText::hiding), picked(it.get(), &ImageText::picked), read(it.get(), &ImageText::read);
        it->fromScreen();
        QCOMPARE(it->state(), u"picking"_s);
        QCOMPARE(hiding.count(), 1);
        QTRY_COMPARE(read.count(), 1);
        QCOMPARE(picked.count(), 1);
        QVERIFY(noted("shot").startsWith("--background --nonotify --region --output " + at("run").toUtf8()));
        // Only the user could have looked into it.
        QVERIFY2(noted("folder").startsWith("drwx------"), noted("folder").constData());
    }
    void theScreenGoesWrong()
    {
        tesseract();
        const auto it = make();
        QSignalSpy picked(it.get(), &ImageText::picked), read(it.get(), &ImageText::read), failed(it.get(), &ImageText::failed);
        // Esc.
        spectacle("exit 0\n");
        it->fromScreen();
        QTRY_COMPARE(picked.count(), 1);
        QCOMPARE(it->state(), QString());
        QCOMPARE(failed.count(), 0);
        spectacle("exit 3\n");
        it->fromScreen();
        QTRY_COMPARE(failed.count(), 1);
        spectacle("echo broken >\"$f\"\n");
        it->fromScreen();
        QTRY_COMPARE(failed.count(), 2);
        QCOMPARE(picked.count(), 3);
        // Tesseract fails after the picture was taken.
        tesseract("cat >/dev/null\nexit 1\n");
        spectacle("cp $H/region.png \"$f\"\n");
        it->fromScreen();
        QTRY_COMPARE(failed.count(), 3);
        QCOMPARE(it->state(), QString());
        QCOMPARE(read.count(), 0);
    }
    void cancelling()
    {
        tesseract("cat >$H/image\nexec sleep 30\n");
        spectacle("cp $H/region.png \"$f\"\nexec sleep 30\n");
        auto it = make();
        QSignalSpy picked(it.get(), &ImageText::picked), read(it.get(), &ImageText::read), failed(it.get(), &ImageText::failed);
        const auto gone = [this] { return !QFile::exists(u"/proc/"_s + QString::fromLatin1(noted("pid").trimmed()) + u"/exe"_s); };
        it->fromScreen();
        QTRY_VERIFY(!noted("pid").isEmpty());
        QCOMPARE(left().size(), 1);
        it->cancel();
        QCOMPARE(picked.count(), 1);
        QCOMPARE(left().size(), 0);
        QTRY_VERIFY(gone());
        // Before Spectacle has started.
        QFile::remove(at("pid"));
        it->fromScreen();
        it->cancel();
        QTest::qWait(500);
        QVERIFY(noted("pid").isEmpty());
        // While Tesseract reads.
        it->fromFile(QUrl::fromLocalFile(at("region.png")));
        QTRY_VERIFY(!noted("image").isEmpty());
        it->cancel();
        QCOMPARE(it->state(), QString());
        QTest::qWait(100);
        QCOMPARE(read.count() + failed.count(), 0);
        // The part is turned off in the middle.
        it->fromScreen();
        QTRY_VERIFY(!noted("pid").isEmpty());
        it.reset();
        QTRY_VERIFY(gone());
        // What an island that was killed left behind.
        QVERIFY(QDir(at("run")).mkpath(u"waldrich-island-picture-abc"_s));
        make();
    }
};

QTEST_MAIN(TestImageText)
#include "tst_imagetext.moc"
