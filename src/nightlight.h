#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <qqmlintegration.h>

// KWin's Night Light: whether it's on and how warm it makes the screen. KWin has no call to set
// either, so this edits its settings, as System Settings does, and KWin follows them at once.
class NightLight : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // KWin can tint this screen.
    Q_PROPERTY(bool available MEMBER m_available NOTIFY changed)
    Q_PROPERTY(bool on MEMBER m_on NOTIFY changed)
    // 0 leaves the colours as they are, 100 is the warmest KWin goes.
    Q_PROPERTY(int warmth READ warmth NOTIFY changed)
    // The screen is tinted now. It isn't by day, when it follows the sun or a timetable.
    Q_PROPERTY(bool tinting READ tinting NOTIFY changed)
    // An app holds it off, or its own shortcut does.
    Q_PROPERTY(bool paused MEMBER m_inhibited NOTIFY changed)
    // When it starts or ends next, in ms since 1970; 0 when it's always on.
    Q_PROPERTY(double nextChange MEMBER m_next NOTIFY changed)

public:
    explicit NightLight(const QString &configFile = QStringLiteral("kwinrc"), QObject *parent = nullptr);
    ~NightLight() override;

    static constexpr int kCoolest = 6500;
    static constexpr int kWarmest = 1000;
    static int warmthOf(int kelvin);
    static int kelvinOf(int warmth);

    int warmth() const { return warmthOf(m_kelvin); }
    bool tinting() const { return m_on && m_running && !m_daylight && !m_inhibited; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setOn(bool on);
    // Choosing how warm also switches it on. By day the screen shows it for a moment.
    Q_INVOKABLE void setWarmth(int warmth);
    Q_INVOKABLE void step(int steps) { setWarmth(warmth() + steps * 5); }

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated);

private:
    void take(const QVariantMap &properties);
    void readConfig();
    void save();
    void call(const QString &method, const QVariantList &args = {});

    QString m_config;
    bool m_available = false;
    bool m_on = false;
    bool m_running = false;
    bool m_daylight = false;
    bool m_inhibited = false;
    int m_kelvin = 4500;
    double m_next = 0;
    // A drag changes it many times a second; KWin reads its settings again each time.
    QTimer m_saving;
    QTimer m_previewEnd;
};
