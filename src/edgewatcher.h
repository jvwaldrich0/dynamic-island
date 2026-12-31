#pragma once

#include <QObject>
#include <QPoint>
#include <QStringList>
#include <qqmlintegration.h>

// Tells when the pointer is pushed against the left or right edge of the island's screen, as reported by
// a KWin script (data/kwin/edges.js) that calls the scriptable slots below over D-Bus. KWin's own screen
// edges do the work, so there's no window at the edge, and what is dragged there still tiles.
class EdgeWatcher : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "lu.waldrich.Island.Edges")
    QML_ELEMENT

    // "left" and "right", the ones to watch. With none the script isn't loaded.
    Q_PROPERTY(QStringList sides READ sides WRITE setSides NOTIFY sidesChanged)
    // Where the island's screen starts. Not its name: on X11 KWin and Qt can call it differently.
    Q_PROPERTY(QPoint origin MEMBER m_origin NOTIFY originChanged)

public:
    explicit EdgeWatcher(QObject *parent = nullptr);
    ~EdgeWatcher() override;

    QStringList sides() const { return m_sides; }
    void setSides(const QStringList &sides);

public Q_SLOTS:
    // The script asks which edges to watch, as a JSON list.
    Q_SCRIPTABLE QString wanted() const;
    // Pushed on the screen that starts there.
    Q_SCRIPTABLE void push(const QString &side, int x, int y);

Q_SIGNALS:
    void sidesChanged();
    void originChanged();
    void pushed(const QString &side);

private:
    QStringList m_sides;
    QPoint m_origin;
};
