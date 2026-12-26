#pragma once
#include <QObject>
#include <QSslSocket>
#include <QtQml/qqmlregistration.h>

/**
 * A small WebSocket client (RFC 6455, text messages) for the server's live connection: remote control and watching
 * together. Written over QSslSocket so the app needs no further Qt module, and it honours the same trusted certificates
 * as the rest of the app.
 */
class Socket : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool open READ isOpen NOTIFY openChanged)
public:
    explicit Socket(QObject *parent = nullptr) : QObject(parent) {}
    bool isOpen() const { return m_open; }

    /// [url] is ws:// or wss://. [authorization] goes in the Authorization header.
    Q_INVOKABLE void connectTo(const QString &url, const QString &authorization);
    Q_INVOKABLE void send(const QString &text);
    Q_INVOKABLE void close();

signals:
    void openChanged();
    void message(const QString &text);
    void closed();

private:
    void read();
    void frame(int opcode, const QByteArray &payload);
    void drop();

    QSslSocket *m_socket = nullptr;
    QByteArray m_buffer, m_partial, m_accept;
    bool m_open = false;
};
