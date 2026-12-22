#pragma once

#include <QObject>
#include <QString>
#include <qqmlintegration.h>

class KModifierKeyInfo;

// The island's end of data/kwin/tiling.js, which tells it about windows being dragged and places
// them: passes the script's calls on to a QML object (Tiling.qml) and its answers back. While it's
// enabled it also follows Ctrl and Alt, which no window of the island's gets to see during a drag.
class WindowTiler : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.jvwaldrich0.DynamicIsland.Tiling")
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // Has began(text), moved(text), finished(text) and act(text).
    Q_PROPERTY(QObject *handler MEMBER m_handler NOTIFY handlerChanged)
    Q_PROPERTY(bool ctrl READ ctrl NOTIFY keysChanged)
    Q_PROPERTY(bool alt READ alt NOTIFY keysChanged)
    // KZones' saved layouts as it keeps them, "" when it has none.
    Q_PROPERTY(QString kzonesLayouts READ kzonesLayouts CONSTANT)

public:
    explicit WindowTiler(QObject *parent = nullptr);
    ~WindowTiler() override;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool ctrl() const { return m_ctrl; }
    bool alt() const { return m_alt; }
    static QString kzonesLayouts();

public Q_SLOTS:
    // A window is being dragged. The answer is whether a snapped one gets its own size back.
    Q_SCRIPTABLE bool began(const QString &text);
    // The answer is whether the island is showing where the window would go.
    Q_SCRIPTABLE bool moved(const QString &text);
    // Let go. The answer is where it goes, { x, y, w, h }, or "null".
    Q_SCRIPTABLE QString finished(const QString &text);
    // A shortcut. The answer is a list of { id, x, y, w, h }.
    Q_SCRIPTABLE QString act(const QString &text);

Q_SIGNALS:
    void enabledChanged();
    void handlerChanged();
    void keysChanged();

private:
    QVariant pass(const char *method, const QString &text);
    void start();
    void stop();

    QObject *m_handler = nullptr;
    KModifierKeyInfo *m_keys = nullptr;
    bool m_enabled = false;
    bool m_loaded = false;
    bool m_ctrl = false;
    bool m_alt = false;
};
