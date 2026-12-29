#pragma once

#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

// The timers of Vitro Clock and what rings there, over D-Bus. It alone keeps them and makes the sound:
// the island shows them and passes on what is clicked.
class ClockLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // The app is installed and answered.
    Q_PROPERTY(bool linked READ linked NOTIFY changed)
    // [{id, label, state (running, paused, idle), total, left, endMs (as Date.now()), pomodoro {phase, round}}]
    Q_PROPERTY(QVariantList timers READ timers NOTIFY changed)
    // [{id, kind (alarm, timer), label, due (as Date.now())}], only what is ringing now.
    Q_PROPERTY(QVariantList rings READ rings NOTIFY changed)
    Q_PROPERTY(int snoozeMinutes READ snoozeMinutes NOTIFY changed)

public:
    // app: the D-Bus name of the clock, another one in tests.
    explicit ClockLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroClock"));

    bool linked() const { return m_linked; }
    QVariantList timers() const { return m_timers; }
    QVariantList rings() const { return m_rings; }
    int snoozeMinutes() const { return m_snooze; }

    Q_INVOKABLE void start(qint64 ms);
    Q_INVOKABLE void startPomodoro(int work, int rest, int longRest, int every);
    // StartTimer, PauseTimer, ResetTimer, SkipPhase, Snooze or Stop; for the last two an empty id means all.
    Q_INVOKABLE void act(const QString &method, const QString &id = QString());
    Q_INVOKABLE void addTime(const QString &id, qint64 ms);

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void unlink();
    void call(const QString &method, const QVariantList &arguments);

    QString m_app;
    bool m_linked = false;
    QVariantList m_timers, m_rings;
    int m_snooze = 10;
};
