#pragma once

#include <QObject>
#include <qqmlintegration.h>

class QAction;

// The global shortcuts, registered with Plasma so they can be changed in System Settings →
// Shortcuts: open or close the panel (Meta+N), and open clipboard history (Meta+Shift+V; Meta+V
// is Plasma's own clipboard popup unless the user moves it), and search (Alt+Space, and Meta on
// its own if asked for; both are Plasma's until the user hands them over), and speaking to Claude
// (Meta+Space).
class PanelShortcut : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // The keys that really open the search ("Alt+Space"), without those that go to another program.
    Q_PROPERTY(QStringList searchKeys READ searchKeys NOTIFY searchKeysChanged)

public:
    explicit PanelShortcut(QObject *parent = nullptr);

    QStringList searchKeys() const;
    // Adds a key ("Meta"), taking it from whatever has it; that keeps its other keys.
    Q_INVOKABLE void takeSearchKey(const QString &key);

Q_SIGNALS:
    void activated();
    void clipboardActivated();
    void searchActivated();
    void voiceActivated();
    void searchKeysChanged();

private:
    QAction *m_action;
    QAction *m_clipboard;
    QAction *m_search;
    QAction *m_voice;
};
