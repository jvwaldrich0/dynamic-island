#pragma once

#include <QByteArray>
#include <QString>
#include <functional>

class QObject;

// What the island keeps in the system's wallet, by name. done isn't called once parent is gone.
namespace Wallet
{
// Empty data for nothing kept there; problem when the wallet couldn't be opened.
void read(QObject *parent, const QString &key, const std::function<void(const QByteArray &data, bool opened)> &done);
void write(QObject *parent, const QString &key, const QByteArray &data, const std::function<void(const QString &problem)> &done);
void clear(QObject *parent, const QString &key);
}
