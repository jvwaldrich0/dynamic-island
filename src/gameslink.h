#pragma once

#include <QObject>
#include <QVariantMap>
#include <qqmlintegration.h>

// The game that runs, the ones played last and the quiet around them, told by Vitro Games over D-Bus. Its service says when
// something changed: nothing is asked in between. It starts the games and holds Plasma's notices; the island shows and asks.
class GamesLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // {running, recent: [{key, name ("" for a hidden one), from (of clock()) or last (ms)}], hold (chosen: hold notices while a game runs),
    // holding (they are held now)}. Empty without the app.
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit GamesLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroGames"));

    QVariantMap state() const { return m_state; }

    // The clock the games are counted with, in ms: it stands still while the computer sleeps, and nobody sets it.
    Q_INVOKABLE static double clock();
    Q_INVOKABLE void start(const QString &key);
    Q_INVOKABLE void hold(bool on);
    // Its window, at a page ("all", "recent") or a game.
    Q_INVOKABLE void open(const QString &page);

Q_SIGNALS:
    void changed();
    // A game couldn't be started: "unknown", "away", "launcher" or "failed".
    void refused(const QString &why);

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void take(const QVariantMap &state);

    QString m_app;
    QVariantMap m_state;
};
