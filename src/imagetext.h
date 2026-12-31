#pragma once

#include <QImage>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QStringList>
#include <QTemporaryDir>
#include <QUrl>
#include <QVariantList>
#include <functional>
#include <memory>
#include <qqmlintegration.h>

// The words in a picture, read by the Tesseract installed here. The picture comes from a region of the screen,
// taken with Spectacle, from a file or from the clipboard, each only when it's asked for, and goes nowhere
// else. Tesseract gets it through a pipe; only Spectacle needs a file, in a folder of our own that is gone
// as soon as the picture has been read, or hasn't.
class ImageText : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // What isn't there, and the package it's in, or "". Looked up again by look().
    Q_PROPERTY(QString missing READ missing NOTIFY looked)
    // Those Tesseract can read: [{ code: "por", name: "Portuguese" }].
    Q_PROPERTY(QVariantList languages READ languages NOTIFY looked)
    // The codes to read with, or none for the usual ones: the system's language and English, of those there are.
    Q_PROPERTY(QStringList chosen MEMBER m_chosen NOTIFY chosenChanged)
    // The names of the ones it reads with.
    Q_PROPERTY(QStringList reads READ reads NOTIFY chosenChanged)
    // "" while there's nothing to do, else "picking" (a region of the screen) or "reading".
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)

public:
    explicit ImageText(QObject *parent = nullptr);
    ~ImageText() override;

    QString missing() const { return m_missing; }
    QVariantList languages() const;
    QStringList reads() const;
    QString state() const { return m_state; }

    Q_INVOKABLE void look();
    // The user picks the region; what's in its way has to be gone after hiding().
    Q_INVOKABLE void fromScreen();
    Q_INVOKABLE void fromFile(const QUrl &file);
    // A picture that was copied, or a copied file of one.
    Q_INVOKABLE void fromClipboard();
    Q_INVOKABLE void cancel();

    // What `tesseract --list-langs` says, without what isn't a language.
    static QStringList readLanguages(const QByteArray &said);
    static QString languageName(const QString &code);
    static QStringList usual(const QStringList &there, const QString &system);

Q_SIGNALS:
    void looked();
    void chosenChanged();
    void stateChanged();
    // The region is about to be picked, and has been, or not.
    void hiding();
    void picked();
    // "" when there are no words in it.
    void read(const QString &text);
    void failed(const QString &problem);

protected:
    // The clipboard; the tests have their own.
    virtual QImage copiedImage() const;
    virtual QList<QUrl> copiedFiles() const;

private:
    void setState(const QString &state);
    void fail(const QString &problem);
    QStringList codes() const;
    // Makes it fit for reading, away from the main thread, and hands it over.
    void prepare(const std::function<QImage()> &load, const QString &problem);
    void recognise(const QByteArray &png);

    QString m_missing;
    QStringList m_there;
    QStringList m_chosen;
    QString m_state;
    QPointer<QProcess> m_process;
    std::unique_ptr<QTemporaryDir> m_folder;
    // Of what was asked for last: an older picture still being prepared is dropped.
    int m_turn = 0;
};
