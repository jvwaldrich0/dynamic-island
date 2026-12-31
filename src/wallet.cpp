#include "wallet.h"

#include <QObject>
#include <qt6keychain/keychain.h>

namespace
{
const QString kService = QStringLiteral("waldrich-island");
}

void Wallet::read(QObject *parent, const QString &key, const std::function<void(const QByteArray &, bool)> &done)
{
    auto *job = new QKeychain::ReadPasswordJob(kService, parent);
    job->setKey(key);
    QObject::connect(job, &QKeychain::Job::finished, parent, [job, done] {
        done(job->binaryData(), job->error() == QKeychain::NoError || job->error() == QKeychain::EntryNotFound);
    });
    job->start();
}

void Wallet::write(QObject *parent, const QString &key, const QByteArray &data, const std::function<void(const QString &)> &done)
{
    auto *job = new QKeychain::WritePasswordJob(kService, parent);
    job->setKey(key);
    job->setBinaryData(data);
    QObject::connect(job, &QKeychain::Job::finished, parent, [job, done] { done(job->error() == QKeychain::NoError ? QString() : job->errorString()); });
    job->start();
}

void Wallet::clear(QObject *parent, const QString &key)
{
    auto *job = new QKeychain::DeletePasswordJob(kService, parent);
    job->setKey(key);
    job->start();
}
