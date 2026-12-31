#pragma once

#include <QDate>
#include <QObject>
#include <QTimer>
#include <qqmlintegration.h>

// The birthdays of Waldrich Contacts, over D-Bus, for among the events. The search finds its people through KRunner.
// It keeps them; the island only shows them and changes nothing.
class ContactsLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    struct Birthday {
        QDate day;
        QString name, title;
    };

    // app: the D-Bus name of the address book, another one in tests.
    explicit ContactsLink(QObject *parent = nullptr, const QString &app = QStringLiteral("lu.waldrich.Contacts"));

    bool hasBirthdays() const { return !m_birthdays.isEmpty(); }
    // On these days.
    // shortcut: only from a year ago to a year ahead, ask for more if someone browses that far.
    QList<Birthday> birthdays(QDate from, QDate to) const;

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    QString m_app;
    QList<Birthday> m_birthdays;
    QTimer m_soon;
    int m_round = 0;
};
