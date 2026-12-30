#include "converter.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>

static QString app()
{
    // It installs in ~/.local/bin, which isn't always in the PATH of the session.
    const QString name = QStringLiteral("waldrich-convert");
    const QString found = QStandardPaths::findExecutable(name);
    return found.isEmpty() ? QStandardPaths::findExecutable(name, {QDir::homePath() + QStringLiteral("/.local/bin")}) : found;
}

static QStringList types()
{
    QStringList all;
    for (const QString &name : {QStringLiteral("waldrich-convert"), QStringLiteral("waldrich-convert-documents")}) { // the second only with an engine for them
        QFile file(QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("kio/servicemenus/%1.desktop").arg(name)));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QStringList lines = QString::fromUtf8(file.read(100'000)).split(QLatin1Char('\n'));
        for (const QString &line : lines)
            if (line.startsWith(QLatin1String("MimeType=")))
                all += line.sliced(9).split(QLatin1Char(';'), Qt::SkipEmptyParts);
    }
    return all;
}

QStringList Converter::convertible(const QStringList &urls)
{
    QStringList files;
    if (urls.isEmpty() || app().isEmpty())
        return files;
    const QStringList known = types();
    for (const QString &text : urls) {
        const QUrl url(text);
        const QFileInfo info(url.toLocalFile());
        if (url.isLocalFile() && url.host().isEmpty() && info.isFile() && known.contains(QMimeDatabase().mimeTypeForFile(info, QMimeDatabase::MatchExtension).name()))
            files.append(info.absoluteFilePath());
    }
    return files;
}

bool Converter::open(const QStringList &urls)
{
    const QStringList files = convertible(urls);
    return !files.isEmpty() && QProcess::startDetached(app(), files);
}
