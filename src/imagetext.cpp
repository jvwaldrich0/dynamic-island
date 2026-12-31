#include "imagetext.h"

#include <KSystemClipboard>
#include <QBuffer>
#include <QDir>
#include <QFile>
#include <QImageReader>
#include <QLocale>
#include <QMimeData>
#include <QPainter>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QtConcurrentRun>

using namespace Qt::StringLiterals;

namespace
{
constexpr int kHideMs = 350;
constexpr int kReadMs = 60 * 1000;
constexpr int kLargest = 5000;
constexpr qsizetype kMostText = 200 * 1000;
const QString kFolder = u"waldrich-island-picture-"_s;

QString runtimeFolder()
{
    // In memory and only the user's own; it's emptied at logout.
    const QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    return runtime.isEmpty() ? QDir::tempPath() : runtime;
}

// Tesseract is made for print at 300 dots an inch, and a screen has a third of that.
QImage enlarged(const QImage &image)
{
    if (image.isNull())
        return image;
    const int side = qMax(image.width(), image.height());
    const double by = side > kLargest ? double(kLargest) / side : side * 3 <= kLargest ? 3 : double(kLargest) / side;
    QImage flat = image;
    if (image.hasAlphaChannel()) {
        // Or what's see-through would be black.
        flat = QImage(image.size(), QImage::Format_RGB32);
        flat.fill(Qt::white);
        QPainter(&flat).drawImage(QRect(QPoint(), image.size()), image);
    }
    return flat.scaled(qMax(1, qRound(image.width() * by)), qMax(1, qRound(image.height() * by)), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8);
}
}

ImageText::ImageText(QObject *parent)
    : QObject(parent)
{
    // Of an island that was killed while a region was being picked.
    QDir runtime(runtimeFolder());
    for (const QString &name : runtime.entryList({kFolder + u'*'}, QDir::Dirs | QDir::NoSymLinks))
        QDir(runtime.filePath(name)).removeRecursively();
    connect(this, &ImageText::looked, this, &ImageText::chosenChanged);
    look();
}

ImageText::~ImageText()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(1000);
    }
}

QStringList ImageText::readLanguages(const QByteArray &said)
{
    static const QRegularExpression code(u"^[A-Za-z][A-Za-z0-9_/-]*$"_s);
    QStringList there;
    for (const QByteArray &line : said.split('\n'))
        if (const QString name = QString::fromUtf8(line.trimmed()); code.match(name).hasMatch() && name != "osd"_L1 && name != "equ"_L1)
            there << name;
    return there;
}

QString ImageText::languageName(const QString &code)
{
    const QLocale::Language language = QLocale::codeToLanguage(code.section(u'_', 0, 0));
    if (language == QLocale::AnyLanguage || language == QLocale::C)
        return code;
    const QString rest = code.section(u'_', 1);
    return QLocale::languageToString(language) + (rest.isEmpty() ? QString() : u" ("_s + rest + u')');
}

QStringList ImageText::usual(const QStringList &there, const QString &system)
{
    QStringList codes;
    for (const QString &code : {QLocale::languageToCode(QLocale(system).language(), QLocale::ISO639Part2T), u"eng"_s})
        if (there.contains(code) && !codes.contains(code))
            codes << code;
    return codes.isEmpty() ? there.first(qMin(there.size(), 1)) : codes;
}

QStringList ImageText::codes() const
{
    QStringList codes;
    for (const QString &code : m_chosen)
        if (m_there.contains(code))
            codes << code;
    return codes.isEmpty() ? usual(m_there, QLocale::system().name()) : codes;
}

QVariantList ImageText::languages() const
{
    QVariantList list;
    for (const QString &code : m_there)
        list << QVariantMap{{u"code"_s, code}, {u"name"_s, languageName(code)}};
    return list;
}

QStringList ImageText::reads() const
{
    QStringList names;
    for (const QString &code : codes())
        names << languageName(code);
    return names;
}

void ImageText::look()
{
    if (QStandardPaths::findExecutable(u"tesseract"_s).isEmpty()) {
        m_there.clear();
        m_missing = u"It needs Tesseract, which isn't installed. The package is called tesseract, or tesseract-ocr on Debian and Ubuntu."_s;
        Q_EMIT looked();
        return;
    }
    auto *process = new QProcess(this);
    process->setProcessChannelMode(QProcess::MergedChannels);
    connect(process, &QProcess::finished, this, [this, process] {
        process->deleteLater();
        m_there = readLanguages(process->readAll());
        m_missing = m_there.isEmpty() ? u"Tesseract has no language to read with. Each has a package of its own: tesseract-data-eng for English on Arch, tesseract-ocr-eng on Debian and Ubuntu."_s : QString();
        Q_EMIT looked();
    });
    process->start(u"tesseract"_s, {u"--list-langs"_s});
}

void ImageText::setState(const QString &state)
{
    if (state == m_state)
        return;
    m_state = state;
    Q_EMIT stateChanged();
}

void ImageText::fail(const QString &problem)
{
    m_folder.reset();
    setState({});
    Q_EMIT failed(problem);
}

void ImageText::cancel()
{
    ++m_turn;
    if (QProcess *process = m_process) {
        m_process = nullptr;
        process->kill();
    }
    m_folder.reset();
    const bool picking = m_state == "picking"_L1;
    setState({});
    if (picking)
        Q_EMIT picked();
}

void ImageText::fromScreen()
{
    cancel();
    if (!m_missing.isEmpty())
        return fail(m_missing);
    if (QStandardPaths::findExecutable(u"spectacle"_s).isEmpty())
        return fail(u"Picking a part of the screen needs Spectacle, which isn't installed. The package is called spectacle."_s);
    // For the user alone, as QTemporaryDir makes them.
    m_folder = std::make_unique<QTemporaryDir>(runtimeFolder() + u'/' + kFolder + u"XXXXXX"_s);
    if (!m_folder->isValid())
        return fail(u"There is nowhere to put the picture."_s);
    const QString file = m_folder->filePath(u"region.png"_s);
    setState(u"picking"_s);
    Q_EMIT hiding();
    QTimer::singleShot(kHideMs, this, [this, turn = m_turn, file] {
        if (turn != m_turn)
            return;
        auto *process = new QProcess(this);
        m_process = process;
        process->setStandardOutputFile(QProcess::nullDevice());
        process->setStandardErrorFile(QProcess::nullDevice());
        const auto over = [this, process, turn, file] {
            process->deleteLater();
            if (turn != m_turn || process != m_process)
                return;
            m_process = nullptr;
            const bool there = QFile::exists(file);
            QImage image;
            if (there)
                image = QImageReader(file).read();
            // It isn't needed on the disk any longer.
            m_folder.reset();
            Q_EMIT picked();
            // None was picked: Esc.
            if (!there && process->error() != QProcess::FailedToStart && process->exitCode() == 0)
                return setState({});
            if (image.isNull())
                return fail(u"The picture of the screen couldn't be taken."_s);
            prepare([image] { return image; }, {});
        };
        connect(process, &QProcess::finished, this, over);
        connect(process, &QProcess::errorOccurred, this, [over](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart)
                over();
        });
        process->start(u"spectacle"_s, {u"--background"_s, u"--nonotify"_s, u"--region"_s, u"--output"_s, file});
    });
}

void ImageText::fromFile(const QUrl &file)
{
    cancel();
    if (!m_missing.isEmpty())
        return fail(m_missing);
    if (!file.isLocalFile())
        return fail(u"Only a file on this computer can be read."_s);
    prepare(
        [path = file.toLocalFile()] {
            QImageReader reader(path);
            reader.setAutoTransform(true);
            return reader.read();
        },
        u"%1 isn't a picture that can be read."_s.arg(file.fileName()));
}

void ImageText::fromClipboard()
{
    cancel();
    if (!m_missing.isEmpty())
        return fail(m_missing);
    if (const QImage image = copiedImage(); !image.isNull())
        return prepare([image] { return image; }, {});
    if (const QList<QUrl> files = copiedFiles(); !files.isEmpty() && files.first().isLocalFile())
        return fromFile(files.first());
    fail(u"There is no picture in the clipboard."_s);
}

QImage ImageText::copiedImage() const
{
    const QMimeData *copied = KSystemClipboard::instance()->mimeData(QClipboard::Clipboard);
    if (!copied || !copied->hasImage())
        return {};
    const QImage image = qvariant_cast<QImage>(copied->imageData());
    return image.isNull() ? QImage::fromData(copied->data(u"image/png"_s)) : image;
}

QList<QUrl> ImageText::copiedFiles() const
{
    const QMimeData *copied = KSystemClipboard::instance()->mimeData(QClipboard::Clipboard);
    return copied ? copied->urls() : QList<QUrl>();
}

void ImageText::prepare(const std::function<QImage()> &load, const QString &problem)
{
    setState(u"reading"_s);
    QtConcurrent::run([load] {
        QByteArray png;
        const QImage image = enlarged(load());
        if (!image.isNull()) {
            QBuffer buffer(&png);
            buffer.open(QIODevice::WriteOnly);
            // Hardly pressed together: it only goes through a pipe.
            image.save(&buffer, "PNG", 90);
        }
        return png;
    }).then(this, [this, turn = m_turn, problem](const QByteArray &png) {
        if (turn != m_turn)
            return;
        if (png.isEmpty())
            fail(problem.isEmpty() ? u"The picture couldn't be read."_s : problem);
        else
            recognise(png);
    });
}

void ImageText::recognise(const QByteArray &png)
{
    auto *process = new QProcess(this);
    m_process = process;
    auto environment = QProcessEnvironment::systemEnvironment();
    // It would take four cores, and isn't faster for it on a small picture.
    environment.insert(u"OMP_THREAD_LIMIT"_s, u"1"_s);
    process->setProcessEnvironment(environment);
    const auto over = [this, process] {
        process->deleteLater();
        if (process != m_process)
            return;
        m_process = nullptr;
        if (process->error() == QProcess::FailedToStart || process->exitStatus() != QProcess::NormalExit || process->exitCode() != 0)
            return fail(u"Tesseract couldn't read the picture."_s);
        setState({});
        // It ends each page with a form feed.
        Q_EMIT read(QString::fromUtf8(process->readAllStandardOutput()).remove(u'\f').trimmed().left(kMostText));
    };
    connect(process, &QProcess::finished, this, over);
    connect(process, &QProcess::errorOccurred, this, [over](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            over();
    });
    QTimer::singleShot(kReadMs, process, &QProcess::kill);
    process->start(u"tesseract"_s, {u"stdin"_s, u"stdout"_s, u"-l"_s, codes().join(u'+')});
    process->write(png);
    process->closeWriteChannel();
}
