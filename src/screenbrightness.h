#pragma once

#include <QDBusMessage>
#include <QMap>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <functional>
#include <qqmlintegration.h>

// How bright each screen is. Plasma's power service knows the laptop's own and most others. An
// external one it has lost, which happens on X11 after a reconnect, is asked directly with ddcutil.
class ScreenBrightness : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Its addon is on: keep the external screens' numbers at hand. Without it they're only read by refresh().
    Q_PROPERTY(bool enabled MEMBER m_enabled WRITE setEnabled NOTIFY enabledChanged)
    // [{ id, name, internal, percent }]; percent is -1 for one that doesn't answer.
    Q_PROPERTY(QVariantList displays READ displays NOTIFY changed)
    // There's an external screen only ddcutil could reach, and it isn't installed.
    Q_PROPERTY(bool needsTool READ needsTool NOTIFY changed)

public:
    // tool: the ddcutil to run, looked up when empty.
    explicit ScreenBrightness(const QString &tool = QString(), QObject *parent = nullptr);

    struct Found {
        int bus;
        QString model;
        bool operator==(const Found &o) const { return bus == o.bus && model == o.model; }
    };
    // The usable screens in `ddcutil detect --brief`.
    static QList<Found> parseDetect(const QString &output);
    // {value, max} from `ddcutil getvcp 10 --brief`; max is 0 when it didn't answer.
    static std::pair<int, int> parseValue(const QString &output);
    static bool isInternal(const QString &output);

    void setEnabled(bool on);
    QVariantList displays() const;
    bool needsTool() const { return m_tool.isEmpty() && missing() > 0; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setPercent(const QString &id, int percent);
    // All of them, 5% a step.
    Q_INVOKABLE void step(int steps);

Q_SIGNALS:
    void enabledChanged();
    void changed();

private Q_SLOTS:
    void onBrightnessChanged(const QString &display, int value, const QString &client, const QString &context);
    void readPlasma();

private:
    struct Screen {
        QString id;
        QString name;
        bool internal = false;
        int value = -1;
        int max = 0;
        int bus = -1;
        int percent() const { return max > 0 && value >= 0 ? qRound(value * 100.0 / max) : -1; }
    };
    // External screens that are on but Plasma doesn't list.
    int missing() const;
    void screensChanged();
    void readOutside();
    void detect();
    void readValue(int bus, int tries = 0);
    void next();
    void run(const QStringList &args, std::function<void(bool, const QString &)> done);

    bool m_enabled = false;
    QString m_tool;
    QList<Screen> m_plasma;
    QList<Screen> m_outside;
    // Only the last answer to a round of questions counts.
    int m_round = 0;
    bool m_wantOutside = false;
    bool m_detected = false;
    // The screens' buses are slow and take one command at a time: only the last value is sent.
    QMap<int, int> m_toSet;
    QMap<int, int> m_failed;
    QList<std::function<void()>> m_toRead;
    QPointer<QProcess> m_process;
    QTimer m_settle;
};
