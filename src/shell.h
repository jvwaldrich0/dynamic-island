#pragma once

#include <QObject>
#include <QString>
#include <qqmlintegration.h>

// The island on the session bus, at /Island of lu.waldrich.Island.Instance: the app menu and Waldrich Dock
// open its settings here, and the dock learns which strip of which screen is taken.
class Shell : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "lu.waldrich.Island")
    QML_ELEMENT
    QML_SINGLETON

    // Whether Waldrich Dock is installed.
    Q_PROPERTY(bool hasDock READ hasDock CONSTANT)

public:
    static constexpr const char *kService = "lu.waldrich.Island.Instance";
    static constexpr const char *kPath = "/Island";
    static constexpr const char *kInterface = "lu.waldrich.Island";

    explicit Shell(QObject *parent = nullptr);

    static bool hasDock();
    // Also starts the dock when it isn't running.
    Q_INVOKABLE static void openDockSettings();
    // This much is kept free along the top of that screen, in Qt's units.
    Q_INVOKABLE void setReserved(const QString &screen, int height);
    // The closed island reaches this far down that screen, reserved or not; corners: the blocks in its corners too.
    Q_INVOKABLE void setTaken(const QString &screen, int height, bool corners);

public Q_SLOTS:
    // token is an XDG activation token, or "".
    Q_SCRIPTABLE void showSettings(const QString &token);
    // Sends the signals below again, for who comes later.
    Q_SCRIPTABLE void askReserved();

Q_SIGNALS:
    Q_SCRIPTABLE void reservedChanged(const QString &screen, int height);
    Q_SCRIPTABLE void takenChanged(const QString &screen, int height, bool corners);
    void settingsRequested();

private:
    QString m_screen;
    int m_height = 0;
    QString m_takenScreen;
    int m_taken = 0;
    bool m_corners = false;
};
