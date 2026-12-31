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
// (Meta+Space), each sidebar in use (none), and the list of all shortcuts while it's on (none).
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
    // The list of shortcuts has one of its own, and its keys that really open it.
    Q_PROPERTY(bool lists READ lists WRITE setLists NOTIFY listKeysChanged)
    Q_PROPERTY(QStringList listKeys READ listKeys NOTIFY listKeysChanged)

public:
    explicit PanelShortcut(QObject *parent = nullptr);

    QStringList searchKeys() const;
    // Adds a key ("Meta"), taking it from whatever has it; that keeps its other keys.
    Q_INVOKABLE void takeSearchKey(const QString &key);

    bool lists() const { return m_list; }
    void setLists(bool on);
    QStringList listKeys() const;
    Q_INVOKABLE void takeListKey(const QString &key);
    // What these keys do now, or "".
    Q_INVOKABLE static QString holder(const QString &key);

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
    void listActivated();
    void listKeysChanged();

private:
    QStringList keysOf(QAction *action) const;
    void take(QAction *action, const QString &key);

    QAction *m_action;
    QAction *m_clipboard;
    QAction *m_search;
    QAction *m_voice;
    QMap<QString, QAction *> m_sides;
    QAction *m_list = nullptr;
};
