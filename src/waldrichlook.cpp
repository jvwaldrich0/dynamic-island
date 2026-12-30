#include "waldrichlook.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

WaldrichLook::WaldrichLook(QObject *parent)
    : QObject(parent)
{
    m_settle.setSingleShot(true);
    m_settle.setInterval(150);
    connect(&m_settle, &QTimer::timeout, this, &WaldrichLook::read);
    m_timeout.setSingleShot(true);
    m_timeout.setInterval(10000);
    connect(&m_timeout, &QTimer::timeout, &m_proc, &QProcess::kill);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &WaldrichLook::watch);

    connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        m_timeout.stop();
        const QByteArray out = m_proc.readAllStandardOutput();
        // It changed while that run was going, so its answer may be out of date.
        if (m_again)
            read();
        else
            setLook(status == QProcess::NormalExit && code == 0 ? parse(out) : QVariantMap());
    });
    connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_timeout.stop();
            setLook({});
        }
    });
    m_proc.setStandardInputFile(QProcess::nullDevice());
    m_proc.setStandardErrorFile(QProcess::nullDevice());

    watch();
    m_settle.stop();
    read();
}

WaldrichLook::~WaldrichLook()
{
    m_proc.disconnect(this);
}

// The definition is replaced by a rename, so its folder is watched; until that exists, the closest one above it.
void WaldrichLook::watch()
{
    const QString folder = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/waldrich"_s;
    const QStringList before = m_watcher.directories();
    QString path = folder;
    while (!QFileInfo(path).isDir() && path != QFileInfo(path).path())
        path = QFileInfo(path).path();
    if (before != QStringList{path}) {
        if (!before.isEmpty())
            m_watcher.removePaths(before);
        m_watcher.addPath(path);
        // Made since it was looked for.
        if (path != folder && QFileInfo(folder).isDir()) {
            watch();
            return;
        }
    } else if (path != folder) {
        // Something else in ~/.config.
        return;
    }
    m_settle.start();
}

void WaldrichLook::read()
{
    if (m_proc.state() != QProcess::NotRunning) {
        m_again = true;
        return;
    }
    m_again = false;
    QString command = QStandardPaths::findExecutable(u"waldrich-look"_s);
    if (command.isEmpty())
        command = QStandardPaths::findExecutable(u"waldrich-look"_s, {QDir::homePath() + u"/.local/bin"_s});
    if (command.isEmpty()) {
        setLook({});
        return;
    }
    m_timeout.start();
    m_proc.start(command, {u"show"_s, u"--json"_s});
}

QVariantMap WaldrichLook::parse(const QByteArray &json)
{
    const QVariantMap look = QJsonDocument::fromJson(json).object().toVariantMap();
    const QString mode = look.value(u"mode"_s).toString();
    if (!look.value(u"applied"_s).toBool() || (mode != "dark"_L1 && mode != "light"_L1))
        return {};
    static const QRegularExpression color(u"^#[0-9a-fA-F]{6}$"_s);
    const QVariantMap colors = look.value(u"colors"_s).toMap();
    for (const QString &name : {u"accent"_s, u"onAccent"_s}) {
        if (!color.match(colors.value(name).toString()).hasMatch())
            return {};
    }
    return look;
}

void WaldrichLook::setLook(const QVariantMap &look)
{
    if (look == m_look)
        return;
    m_look = look;
    Q_EMIT changed();
}
