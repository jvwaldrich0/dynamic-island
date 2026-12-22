#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariantMap>
#include <qqmlintegration.h>

// The NVIDIA card's numbers for its addon, from the driver's own nvidia-smi. Asks nothing while off,
// nor while the card sleeps: on laptops that switch cards, asking would wake it and use the battery.
class NvidiaStats : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled MEMBER m_enabled WRITE setEnabled NOTIFY enabledChanged)
    // nvidia-smi is installed.
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool asleep MEMBER m_asleep NOTIFY changed)
    // { name, driver, use, heat, memoryUsed, memoryTotal (MiB), power (W), clock (MHz), fan }; -1 for
    // what the card doesn't tell. Empty until the first answer.
    Q_PROPERTY(QVariantMap card MEMBER m_card NOTIFY changed)

public:
    explicit NvidiaStats(QObject *parent = nullptr);

    void setEnabled(bool on);
    bool available() const { return !m_program.isEmpty(); }

    // One line of `nvidia-smi --query-gpu=... --format=csv,noheader,nounits`, in kFields' order.
    static QVariantMap parse(const QString &line);
    // Whether every NVIDIA display device under a /sys/bus/pci/devices folder is powered down.
    static bool sleeping(const QString &devices);

Q_SIGNALS:
    void enabledChanged();
    void changed();

private:
    void read();

    bool m_enabled = false;
    bool m_asleep = false;
    QString m_program;
    QVariantMap m_card;
    QTimer m_timer;
    QPointer<QProcess> m_process;
};
