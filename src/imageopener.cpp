#include "imageopener.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>

QString ImageOpener::image(const QString &file)
{
    const QUrl url = file.startsWith(QLatin1Char('/')) ? QUrl::fromLocalFile(file) : QUrl(file);
    const QFileInfo info(url.toLocalFile());
    if (!url.isLocalFile() || !url.host().isEmpty() || !info.isFile())
        return {};
    const QMimeType type = QMimeDatabase().mimeTypeForFile(info, QMimeDatabase::MatchExtension);
    return type.name().startsWith(QLatin1String("image/")) ? QUrl::fromLocalFile(info.absoluteFilePath()).toString(QUrl::FullyEncoded) : QString();
}

bool ImageOpener::open(const QString &file)
{
    const QUrl url(image(file));
    if (url.isEmpty())
        return false;
    // It installs in ~/.local/bin, which isn't always in the PATH of the session.
    const QString name = QStringLiteral("waldrich-images");
    QString app = QStandardPaths::findExecutable(name);
    if (app.isEmpty())
        app = QStandardPaths::findExecutable(name, {QDir::homePath() + QStringLiteral("/.local/bin")});
    if (!app.isEmpty() && QProcess::startDetached(app, {url.toLocalFile()}))
        return true;
    return QDesktopServices::openUrl(url);
}
