#pragma once

#include <QMap>
#include <QObject>
#include <QVariantMap>
#include <qqmlintegration.h>

class QAction;

// The global shortcuts, registered with Plasma so they can be changed in System Settings →
// Shortcuts: open or close the panel (Meta+N), and open clipboard history (Meta+Shift+V; Meta+V
// is Plasma's own clipboard popup unless the user moves it), and search (Meta on its own, and
// Alt+Space; both are Plasma's until the user hands them over), and speaking to Claude
// (Meta+Space), and each sidebar in use (none).
class PanelShortcut : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // The keys that really open the search ("Alt+Space"), without those that go to another program.
    Q_PROPERTY(QStringList searchKeys READ searchKeys NOTIFY searchKeysChanged)
    // The sidebars in use, "left" and "right": only those have a shortcut, with no keys until the user picks some.
    Q_PROPERTY(QStringList sides READ sides WRITE setSides NOTIFY sidesChanged)
    // The keys of each of them, as { left: "Meta+Z" }.
    Q_PROPERTY(QVariantMap sideKeys READ sideKeys NOTIFY sidesChanged)

public:
    explicit PanelShortcut(QObject *parent = nullptr);

    QStringList searchKeys() const;
    // Adds a key ("Meta"), taking it from whatever has it; that keeps its other keys.
    Q_INVOKABLE void takeSearchKey(const QString &key);

    QStringList sides() const { return m_sides.keys(); }
    void setSides(const QStringList &sides);
    QVariantMap sideKeys() const;
    // System Settings, at the shortcuts.
    Q_INVOKABLE static void openSettings();

Q_SIGNALS:
    void activated();
    void clipboardActivated();
    void searchActivated();
    void voiceActivated();
    void searchKeysChanged();
    void sideActivated(const QString &side);
    void sidesChanged();

private:
    QAction *m_action;
    QAction *m_clipboard;
    QAction *m_search;
    QAction *m_voice;
    QMap<QString, QAction *> m_sides;
};
