#include "calendarsource.h"

#include <KCalendarCore/Event>
#include <KCalendarCore/ICalFormat>
#include <KCalendarCore/MemoryCalendar>
#include <KCalendarCore/OccurrenceIterator>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QtConcurrent/QtConcurrentRun>
#include <QJsonObject>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QTimeZone>
#include <algorithm>

namespace
{
constexpr int kRefreshMs = 15 * 60 * 1000;
constexpr int kRetryMs = 60 * 1000;
// Opening the panel re-downloads after this, so a just-added event shows up.
constexpr int kOpenStaleMs = 60 * 1000;
constexpr int kTransferTimeoutMs = 30 * 1000;
// shortcut: months outside this show no Google events, ask per month if someone browses that far.
constexpr int kAccountMonthsBack = 3;
constexpr int kAccountMonthsAhead = 12;
// Where the account's calendar is kept among the links'.
const QString kAccountKey = QStringLiteral("google");
}

CalendarSource::CalendarSource(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
{
    m_net->setTransferTimeout(kTransferTimeoutMs);
    // One quick retry after a failed round (e.g. Wi-Fi still connecting after login).
    m_retry.setSingleShot(true);
    m_retry.setInterval(kRetryMs);
    connect(&m_retry, &QTimer::timeout, this, &CalendarSource::refresh);
    m_timer.setInterval(kRefreshMs);
    connect(&m_timer, &QTimer::timeout, this, &CalendarSource::refresh);
    m_timer.start();
}

CalendarSource::Parsed CalendarSource::parse(const QByteArray &icsDoc)
{
    auto calendar = KCalendarCore::MemoryCalendar::Ptr::create(QTimeZone::systemTimeZone());
    KCalendarCore::ICalFormat format;
    if (!format.fromRawString(calendar, icsDoc))
        return Parsed();
    // Parsed on a pool thread but read and deleted on the main one, so it has to belong there.
    if (auto *app = QCoreApplication::instance())
        calendar->moveToThread(app->thread());
    return calendar;
}

CalendarSource::Parsed CalendarSource::fromGoogle(const QJsonArray &events)
{
    auto calendar = KCalendarCore::MemoryCalendar::Ptr::create(QTimeZone::systemTimeZone());
    for (const auto &value : events) {
        const QJsonObject o = value.toObject();
        // "Working from home" and the like fill every day and aren't events.
        if (o[u"status"].toString() == u"cancelled" || o[u"eventType"].toString() == u"workingLocation")
            continue;
        const QJsonObject start = o[u"start"].toObject();
        const QJsonObject end = o[u"end"].toObject();
        auto event = KCalendarCore::Event::Ptr::create();
        if (start.contains(u"date")) {
            event->setDtStart(QDate::fromString(start[u"date"].toString(), Qt::ISODate).startOfDay());
            // Google's end is the day after, KCalendarCore's the last day.
            event->setDtEnd(QDate::fromString(end[u"date"].toString(), Qt::ISODate).addDays(-1).startOfDay());
            event->setAllDay(true);
        } else {
            event->setDtStart(QDateTime::fromString(start[u"dateTime"].toString(), Qt::ISODate).toLocalTime());
            event->setDtEnd(QDateTime::fromString(end[u"dateTime"].toString(), Qt::ISODate).toLocalTime());
        }
        if (!event->dtStart().isValid() || !event->dtEnd().isValid())
            continue;
        event->setUid(o[u"id"].toString());
        event->setSummary(o[u"summary"].toString());
        event->setLocation(o[u"location"].toString());
        event->setDescription(o[u"description"].toString());
        // The meeting's own link: Meet's, or the one another service (Zoom, Teams) added.
        QString link = o[u"hangoutLink"].toString();
        for (const auto &entry : o[u"conferenceData"].toObject()[u"entryPoints"].toArray()) {
            if (link.isEmpty() && entry[u"entryPointType"].toString() == u"video")
                link = entry[u"uri"].toString();
        }
        event->setUrl(QUrl(link));
        calendar->addEvent(event);
    }
    return calendar;
}

QList<CalendarSource::Occurrence> CalendarSource::expand(const QList<QByteArray> &icsDocs, const QDateTime &from, const QDateTime &to)
{
    QList<Parsed> calendars;
    for (const auto &doc : icsDocs)
        calendars.append(parse(doc));
    return expand(calendars, from, to);
}

QList<CalendarSource::Occurrence> CalendarSource::expand(const QList<Parsed> &calendars, const QDateTime &from, const QDateTime &to)
{
    QList<Occurrence> out;
    for (const auto &calendar : calendars) {
        if (!calendar)
            continue;
        KCalendarCore::OccurrenceIterator it(*calendar, from, to);
        while (it.hasNext()) {
            it.next();
            const auto incidence = it.incidence();
            if (incidence->type() != KCalendarCore::IncidenceBase::TypeEvent || incidence->status() == KCalendarCore::Incidence::StatusCanceled)
                continue;
            const QString link = meetingLink(incidence->location() + QLatin1Char(' ') + incidence->description() + QLatin1Char(' ') + incidence->url().toString());
            const QString note = incidence->description().section(QLatin1Char('\n'), 0, 0).trimmed().left(60);
            out.append({incidence->summary(), it.occurrenceStartDate(), it.occurrenceEndDate(), incidence->allDay(), link, note});
        }
    }
    std::sort(out.begin(), out.end(), [](const Occurrence &a, const Occurrence &b) {
        return a.start < b.start;
    });
    return out;
}

QList<CalendarSource::Occurrence> CalendarSource::upcoming(const QList<QByteArray> &icsDocs, const QDateTime &now, int count)
{
    QList<Parsed> calendars;
    for (const auto &doc : icsDocs)
        calendars.append(parse(doc));
    return upcoming(calendars, now, count);
}

QList<CalendarSource::Occurrence> CalendarSource::upcoming(const QList<Parsed> &calendars, const QDateTime &now, int count)
{
    return upcoming(expand(calendars, now.date().startOfDay(), now.date().addDays(2).startOfDay()), now, count);
}

QList<CalendarSource::Occurrence> CalendarSource::upcoming(QList<Occurrence> occ, const QDateTime &now, int count)
{
    occ.erase(std::remove_if(occ.begin(), occ.end(),
                             [&now](const Occurrence &o) {
                                 // All-day events end at 00:00 of their last day; they last until the next midnight.
                                 const auto end = o.allDay ? o.end.date().addDays(1).startOfDay() : o.end;
                                 return end <= now;
                             }),
              occ.end());
    return occ.mid(0, count);
}

void CalendarSource::setRefreshMinutes(int minutes)
{
    if (minutes < 1 || minutes == refreshMinutes())
        return;
    m_timer.start(minutes * 60000);
    Q_EMIT changed();
}

void CalendarSource::setTransferTimeout(int ms)
{
    m_net->setTransferTimeout(ms);
}

void CalendarSource::setUrls(const QStringList &urls)
{
    if (urls == m_urls)
        return;
    m_urls = urls;
    restart();
}

QStringList CalendarSource::wanted() const
{
    QStringList out = m_urls;
    if (linked())
        out.removeIf([this](const QString &url) { return m_link->coversUrl(url); });
    return out;
}

void CalendarSource::setLink(CalendarLink *link)
{
    if (link == m_link)
        return;
    if (m_link)
        disconnect(m_link, nullptr, this, nullptr);
    m_link = link;
    if (link)
        connect(link, &CalendarLink::changed, this, &CalendarSource::linkChanged);
    linkChanged();
}

void CalendarSource::setContacts(ContactsLink *contacts)
{
    if (contacts == m_contacts)
        return;
    if (m_contacts)
        disconnect(m_contacts, nullptr, this, nullptr);
    m_contacts = contacts;
    if (contacts)
        connect(contacts, &ContactsLink::changed, this, &CalendarSource::changed);
    Q_EMIT changed();
}

// It can have taken over something that the island got by itself, or given it back.
void CalendarSource::linkChanged()
{
    const QStringList urls = wanted();
    if (urls == m_wanted && usesAccount() == m_usedAccount) {
        Q_EMIT changed();
        return;
    }
    QStringList keep = urls;
    if (usesAccount() && m_usedAccount)
        keep << kAccountKey;
    const auto old = [&keep](const auto &it) { return !keep.contains(it.key()); };
    m_parsed.removeIf(old);
    m_hashes.removeIf(old);
    m_wanted = urls;
    m_usedAccount = usesAccount();
    ++m_generation;
    m_pending = m_parsing = 0;
    Q_EMIT changed();
    refresh();
}

void CalendarSource::setAccount(GoogleAccount *account)
{
    if (account == m_account)
        return;
    if (m_account)
        disconnect(m_account, nullptr, this, nullptr);
    m_account = account;
    const auto follow = [this] {
        if (usesAccount() == m_usedAccount) {
            Q_EMIT changed();
            return;
        }
        m_usedAccount = usesAccount();
        restart();
    };
    if (account)
        connect(account, &GoogleAccount::changed, this, follow);
    follow();
}

void CalendarSource::restart()
{
    m_hashes.clear();
    m_parsed.clear();
    m_wanted = wanted();
    // Whatever is still on its way belongs to the old ones and no longer counts.
    ++m_generation;
    m_pending = 0;
    m_parsing = 0;
    Q_EMIT changed();
    refresh();
}

void CalendarSource::refresh()
{
    const QStringList urls = wanted();
    if ((urls.isEmpty() && !usesAccount()) || m_pending > 0 || m_parsing > 0)
        return;
    const int generation = m_generation;
    m_lastAttempt = QDateTime::currentDateTime();
    m_pending = urls.size() + (usesAccount() ? 1 : 0);
    m_roundFailed = false;
    for (const auto &url : urls) {
        auto *reply = m_net->get(QNetworkRequest(QUrl(url)));
        connect(reply, &QNetworkReply::finished, this, [this, reply, url, generation] {
            reply->deleteLater();
            if (generation != m_generation)
                return;
            // Never log the URL: it is a secret link.
            if (reply->error() == QNetworkReply::NoError) {
                const QByteArray doc = reply->readAll();
                // The same file as the last good one (the usual case) needs no new parse.
                const QByteArray hash = QCryptographicHash::hash(doc, QCryptographicHash::Sha256);
                if (hash != m_hashes.value(url) || !m_parsed.contains(url))
                    parseLater(url, doc, hash);
            } else
                m_roundFailed = true;
            --m_pending;
            finishRound();
        });
    }
    if (usesAccount())
        refreshAccount();
}

void CalendarSource::refreshAccount()
{
    const int generation = m_generation;
    const QDateTime now = QDateTime::currentDateTime();
    m_account->fetchEvents(now.addMonths(-kAccountMonthsBack), now.addMonths(kAccountMonthsAhead), [this, generation](bool ok, const QJsonArray &events) {
        if (generation != m_generation)
            return;
        if (ok)
            m_parsed.insert(kAccountKey, fromGoogle(events));
        else
            m_roundFailed = true;
        --m_pending;
        finishRound();
    });
}

void CalendarSource::refreshIfStale()
{
    if (!m_ok || !m_lastAttempt.isValid() || m_lastAttempt.msecsTo(QDateTime::currentDateTime()) >= kOpenStaleMs)
        refresh();
}

QString CalendarSource::meetingLink(const QString &text)
{
    static const QRegularExpression re(QStringLiteral("https://(?:meet\\.google\\.com/|[\\w.-]*zoom\\.us/j/|teams\\.microsoft\\.com/l/meetup-join/)[^\\s<>\"]+"));
    return re.match(text).captured();
}

QVariantList CalendarSource::toVariant(const QList<Occurrence> &occ) const
{
    QVariantList out;
    for (const auto &o : occ) {
        out.append(QVariantMap{
            {QStringLiteral("title"), o.title},
            {QStringLiteral("start"), o.start},
            {QStringLiteral("end"), o.end},
            {QStringLiteral("allDay"), o.allDay},
            {QStringLiteral("link"), o.link},
            {QStringLiteral("note"), o.note},
            {QStringLiteral("reminds"), o.reminds},
        });
    }
    return out;
}

void CalendarSource::finishRound()
{
    if (m_pending > 0 || m_parsing > 0)
        return;
    m_ok = !m_roundFailed;
    m_loaded = true;
    if (m_ok)
        m_lastSuccess = QDateTime::currentDateTime();
    else if (!m_retry.isActive())
        m_retry.start();
    Q_EMIT changed();
}

void CalendarSource::parseLater(const QString &url, const QByteArray &doc, const QByteArray &hash)
{
    const int generation = m_generation;
    ++m_parsing;
    auto *watcher = new QFutureWatcher<Parsed>(this);
    connect(watcher, &QFutureWatcher<Parsed>::finished, this, [this, watcher, url, hash, generation] {
        watcher->deleteLater();
        if (generation != m_generation)
            return;
        --m_parsing;
        // Not iCal (a sign-in page instead of the calendar, say): a failed round, and the last
        // good calendar stays.
        if (const Parsed calendar = watcher->result()) {
            m_parsed.insert(url, calendar);
            m_hashes.insert(url, hash);
        } else {
            m_roundFailed = true;
        }
        finishRound();
    });
    watcher->setFuture(QtConcurrent::run(&CalendarSource::parse, doc));
}

QList<CalendarSource::Occurrence> CalendarSource::forDays(const QList<Occurrence> &occ, QDate from, QDate to)
{
    const QDateTime start = from.startOfDay();
    const QDateTime end = to.addDays(1).startOfDay();
    QList<Occurrence> out;
    for (const auto &o : occ) {
        // All-day events end at 00:00 of their last day, so they're compared by date, last day included.
        const bool on = o.allDay ? o.start.date() <= to && qMax(o.end.date(), o.start.date()) >= from
                                 : o.start < end && (o.end > start || (o.end == o.start && o.start >= start));
        if (on)
            out.append(o);
    }
    return out;
}

QList<CalendarSource::Occurrence> CalendarSource::all(QDate from, QDate to) const
{
    const QList<Occurrence> events = this->events(from, to);
    QList<Occurrence> out;
    const auto birthdays = m_contacts ? m_contacts->birthdays(from, to) : QList<ContactsLink::Birthday>();
    for (const auto &one : birthdays) {
        // Google and others have a calendar of birthdays too.
        const bool there = std::any_of(events.begin(), events.end(), [&one](const Occurrence &o) { return o.allDay && o.start.date() == one.day && o.title.contains(one.name, Qt::CaseInsensitive); });
        if (!there)
            out.append({one.title, one.day.startOfDay(), one.day.startOfDay(), true, {}, QStringLiteral("Birthday")});
    }
    if (out.isEmpty())
        return events;
    out += events;
    std::stable_sort(out.begin(), out.end(), [](const Occurrence &a, const Occurrence &b) { return a.start < b.start; });
    return out;
}

QList<CalendarSource::Occurrence> CalendarSource::events(QDate from, QDate to) const
{
    const auto own = expand(m_parsed.values(), from.startOfDay(), to.addDays(1).startOfDay());
    if (!linked())
        return own;
    // The app's copy of these stopped, and the island has them fresh.
    QStringList fresh = m_parsed.keys();
    const auto stale = m_link->staleFor(fresh, fresh.contains(kAccountKey) && m_account ? m_account->email() : QString());
    QList<Occurrence> out;
    QSet<QString> seen;
    const auto same = [](const Occurrence &o) { return o.title.simplified() + u'\n' + QString::number(o.start.toMSecsSinceEpoch()) + u'\n' + QString::number(o.end.toMSecsSinceEpoch()) + (o.allDay ? u'd' : u't'); };
    for (const auto &o : m_link->occurrences(from, to)) {
        if (stale.contains(o.calendar))
            continue;
        out.append({o.title, o.start, o.end, o.allDay, o.link, {}, o.reminds});
        seen << same(out.last());
    }
    // The same event also from elsewhere, like a server of which the island has the address.
    for (const auto &o : own)
        if (!seen.contains(same(o)))
            out.append(o);
    std::stable_sort(out.begin(), out.end(), [](const Occurrence &a, const Occurrence &b) { return a.start < b.start; });
    return out;
}

QVariantList CalendarSource::occurrences(QDate from, QDate to) const
{
    return toVariant(forDays(all(from, to), from, to));
}

QVariantList CalendarSource::upNext(int count) const
{
    return toVariant(upcoming(all(QDate::currentDate(), QDate::currentDate().addDays(1)), QDateTime::currentDateTime(), count));
}
