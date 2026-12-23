#include "appsearch.h"

#include <KConfigGroup>
#include <KIO/ApplicationLauncherJob>
#include <KRunner/AbstractRunner>
#include <KRunner/Action>
#include <KRunner/QueryMatch>
#include <KRunner/ResultsModel>
#include <KService>
#include <KSharedConfig>
#include <PlasmaActivities/ResourceInstance>
#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultSet>
#include <PlasmaActivities/Stats/Terms>
#include <QIcon>

namespace
{
constexpr int kFrequent = 12;
// More than fits is only more to draw.
constexpr int kMostResults = 60;
const QLatin1String kScheme("applications:");
}

AppSearch::AppSearch(QObject *parent)
    : QObject(parent)
{
    // The runners answer one after the other, each with several changes to the model.
    m_reading.setSingleShot(true);
    m_reading.setInterval(15);
    connect(&m_reading, &QTimer::timeout, this, &AppSearch::read);
}

AppSearch::~AppSearch() = default;

void AppSearch::prepare()
{
    if (!m_model) {
        m_model = new KRunner::ResultsModel(this);
        // KRunner's own setting for what comes first, and its default.
        const KConfigGroup first = KSharedConfig::openConfig(QStringLiteral("krunnerrc"))->group(QStringLiteral("Plugins")).group(QStringLiteral("Favorites"));
        m_model->setFavoriteIds(first.readEntry("plugins", QStringList{QStringLiteral("krunner_services"), QStringLiteral("krunner_systemsettings")}));
        const auto later = [this] {
            if (!m_reading.isActive())
                m_reading.start();
        };
        connect(m_model, &QAbstractItemModel::modelReset, this, later);
        connect(m_model, &QAbstractItemModel::layoutChanged, this, later);
        connect(m_model, &QAbstractItemModel::rowsInserted, this, later);
        connect(m_model, &QAbstractItemModel::rowsRemoved, this, later);
        connect(m_model, &QAbstractItemModel::rowsMoved, this, later);
        connect(m_model, &QAbstractItemModel::dataChanged, this, later);
        connect(m_model, &KRunner::ResultsModel::queryingChanged, this, [this] {
            // What was found last must be there before anyone hears that the search is over.
            if (!m_model->querying())
                read();
            Q_EMIT queryingChanged();
        });
        connect(m_model, &KRunner::ResultsModel::queryStringChangeRequested, this, &AppSearch::queryRequested);
    }

    using namespace KActivities::Stats;
    using namespace KActivities::Stats::Terms;
    // More than are shown, as some may be gone by now.
    const ResultSet used(UsedResources | HighScoredFirst | Agent::any() | Type::any() | Activity::any() | Url::startsWith(kScheme) | Limit(3 * kFrequent));
    QStringList ids;
    for (const auto &result : used)
        ids << result.resource().mid(kScheme.size());
    const QVariantList frequent = apps(ids, kFrequent);
    if (frequent != m_frequent) {
        m_frequent = frequent;
        Q_EMIT frequentChanged();
    }
}

QVariantList AppSearch::apps(const QStringList &ids, int most)
{
    QVariantList list;
    QStringList seen;
    for (const QString &id : ids) {
        const KService::Ptr service = KService::serviceByStorageId(id);
        if (!service || service->noDisplay() || service->exec().isEmpty() || seen.contains(service->storageId()))
            continue;
        seen << service->storageId();
        list << QVariantMap{{QStringLiteral("key"), service->storageId()}, {QStringLiteral("title"), service->name()}, {QStringLiteral("icon"), service->icon()}};
        if (list.size() == most)
            break;
    }
    return list;
}

QVariantList AppSearch::installed()
{
    QStringList ids;
    const KService::List services = KService::allServices();
    for (const KService::Ptr &service : services)
        if (service->isApplication() && service->showInCurrentDesktop())
            ids << service->storageId();
    return apps(ids, ids.size());
}

QString AppSearch::themeIcon(const QStringList &names)
{
    for (const QString &name : names)
        if (QIcon::hasThemeIcon(name))
            return name;
    return {};
}

void AppSearch::setQuery(const QString &query)
{
    if (query == m_query)
        return;
    m_query = query;
    if (m_model)
        m_model->setQueryString(query);
    Q_EMIT queryChanged();
    if (query.trimmed().isEmpty())
        read();
}

bool AppSearch::querying() const
{
    return m_model && m_model->querying();
}

void AppSearch::read()
{
    m_reading.stop();
    QVariantList list;
    if (m_model && !m_query.trimmed().isEmpty()) {
        for (int row = 0; row < qMin(m_model->rowCount(), kMostResults); ++row) {
            const QModelIndex index = m_model->index(row, 0);
            const KRunner::QueryMatch match = m_model->getQueryMatch(index);
            QVariantList actions;
            const auto matchActions = match.actions();
            for (const KRunner::Action &action : matchActions)
                actions << QVariantMap{{QStringLiteral("text"), action.text()}, {QStringLiteral("icon"), action.iconSource()}};
            list << QVariantMap{
                {QStringLiteral("key"), match.id()},
                {QStringLiteral("runner"), match.runner() ? match.runner()->id() : QString()},
                {QStringLiteral("title"), match.text()},
                {QStringLiteral("subtitle"), match.subtext()},
                {QStringLiteral("category"), match.matchCategory()},
                {QStringLiteral("icon"), match.iconName().isEmpty() ? QVariant(match.icon()) : QVariant(match.iconName())},
                {QStringLiteral("actions"), actions},
            };
        }
        // Between two letters the model is empty for a moment; the list would blink.
        if (list.isEmpty() && m_model->querying())
            return;
    }
    if (list.isEmpty() && m_results.isEmpty())
        return;
    m_results = list;
    Q_EMIT resultsChanged();
}

void AppSearch::run(const QString &key, int action)
{
    if (!m_model)
        return;
    for (int row = 0; row < m_model->rowCount(); ++row) {
        const QModelIndex index = m_model->index(row, 0);
        if (m_model->getQueryMatch(index).id() != key)
            continue;
        if (action >= 0)
            m_model->runAction(index, action);
        else
            m_model->run(index);
        return;
    }
}

void AppSearch::launch(const QString &key)
{
    const KService::Ptr service = KService::serviceByStorageId(key);
    if (!service)
        return;
    // Counted like an app started from Plasma's own menu.
    KActivities::ResourceInstance::notifyAccessed(QUrl(kScheme + service->storageId()), QStringLiteral("org.kde.krunner"));
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->start();
}

void AppSearch::clear()
{
    setQuery(QString());
    if (m_model)
        m_model->clear();
}

void AppSearch::openSettings()
{
    if (const KService::Ptr page = KService::serviceByDesktopName(QStringLiteral("kcm_krunnersettings")))
        (new KIO::ApplicationLauncherJob(page))->start();
}
