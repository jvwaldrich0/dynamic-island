#pragma once

#include <QDate>
#include <QJsonArray>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

// The calendars of Vitro Calendar, over D-Bus. It keeps them and reminds of them; the island only shows them.
class CalendarLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // The app is installed and answered.
    Q_PROPERTY(bool linked READ linked NOTIFY changed)

public:
    struct Occurrence {
        QString calendar, title, link;
        QDateTime start, end;
        bool allDay = false;
        bool reminds = false; // the app does it, as a notification
    };

    // app: the D-Bus name of the calendar, another one in tests.
    explicit CalendarLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroCalendar"));

    bool linked() const { return m_linked; }
    // On these days. Months that weren't asked before come a moment later, with changed().
    QList<Occurrence> occurrences(QDate from, QDate to);

    // What the island also gets by itself is shown once, from who has it fresh.
    // The app has this .ics address, or this Google calendar, and its copy is up to date.
    bool coversUrl(const QString &url) const;
    bool coversGoogle(const QString &id) const { return m_google.contains(id); }
    // It has them, but its copy stopped: these are its calendars to leave out where the island has its own.
    QSet<QString> staleFor(const QStringList &urls, const QString &google) const;
    // The name of a calendar in a secret address of Google.
    static QString googleId(const QString &url);

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void unlink();
    void fetchEvents(const QJsonObject &state);

    QString m_app;
    bool m_linked = false;
    QDate m_from, m_to;
    QList<Occurrence> m_events;
    QSet<QString> m_google, m_marks;
    QHash<QString, QString> m_staleGoogle, m_staleMarks; // and the calendar
    QTimer m_soon;
    int m_round = 0;
};
