#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <qqmlintegration.h>

// Whether a full-screen window covers the island's screen, or windows fill its top, as reported by a KWin script
// (data/kwin/fullscreen.js) that calls the scriptable slots below over D-Bus.
class FullScreenWatcher : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "lu.waldrich.Island.FullScreen")
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QString screenName READ screenName WRITE setScreenName NOTIFY screenNameChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    // A maximized window, or a few side by side, reach along the whole top of the screen.
    Q_PROPERTY(bool filled READ filled NOTIFY filledChanged)
    // How far down that screen what panels, docks and the island keep free at its top reaches; -1 until KWin tells.
    Q_PROPERTY(int freeTop READ freeTop NOTIFY freeTopChanged)
    // The name of the main screen, "" until KWin tells. On Wayland Qt doesn't know it: its own primary
    // screen is the first one it was told of.
    Q_PROPERTY(QString primary READ primary NOTIFY primaryChanged)

public:
    explicit FullScreenWatcher(QObject *parent = nullptr);
    ~FullScreenWatcher() override;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QString screenName() const { return m_screen; }
    void setScreenName(const QString &name);
    bool active() const { return m_active; }
    bool filled() const { return m_filled; }
    QString primary() const { return m_primary; }
    int freeTop() const { return m_tops.value(m_screen, -1).toInt(); }
    // Maximizes the window in front, or gives it its size back, as its own shortcut would.
    Q_INVOKABLE void toggleMaximized();
    // Whether this instance owns the D-Bus name and its script is loaded into KWin.
    bool loaded() const { return m_loaded; }

public Q_SLOTS:
    // Another window became active. No window, or the island's own surface taking the
    // keyboard, is ignored so the open panel doesn't close.
    Q_SCRIPTABLE void reportActivated(const QString &resourceClass);
    // The screens covered by a full-screen window, as a JSON list of names.
    Q_SCRIPTABLE void reportCovered(const QString &outputs);
    // The screens whose top is filled, as a JSON list of names.
    Q_SCRIPTABLE void reportFilled(const QString &outputs);
    // As a JSON object, by the screens' names.
    Q_SCRIPTABLE void reportTops(const QString &tops);
    // Another screen is the main one.
    Q_SCRIPTABLE void reportPrimary(const QString &output);

Q_SIGNALS:
    void enabledChanged();
    void screenNameChanged();
    void activeChanged();
    void filledChanged();
    void primaryChanged();
    void freeTopChanged();
    // The user switched to another app's window.
    void switched();

private:
    void update();
    void loadScript();
    void unloadScript();

    bool m_enabled = false;
    bool m_loaded = false;
    QString m_screen;
    QStringList m_coveredOutputs;
    bool m_active = false;
    QStringList m_filledOutputs;
    bool m_filled = false;
    QString m_primary;
    QVariantMap m_tops;
};
