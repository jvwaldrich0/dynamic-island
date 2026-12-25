#pragma once

#include <QDate>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

// The people of Vitro Contacts, over D-Bus: found by the search, and their birthdays among the events.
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
    explicit ContactsLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroContacts"));

    // Asks who matches the query; the answer comes with found().
    void find(const QString &query, int most);
    // The people of an answer as the search's results, with their first number and e-mail to copy.
    static QVariantList results(const QByteArray &answer);
    void show(qint64 person) const;

    bool hasBirthdays() const { return !m_birthdays.isEmpty(); }
    // On these days.
    // shortcut: only from a year ago to a year ahead, ask for more if someone browses that far.
    QList<Birthday> birthdays(QDate from, QDate to) const;

Q_SIGNALS:
    void changed();
    void found(const QString &query, const QVariantList &people);

private Q_SLOTS:
    void fetch();

private:
    QString m_app;
    QList<Birthday> m_birthdays;
    QTimer m_soon;
    int m_round = 0;
};
