#include "socket.h"
#include <QCryptographicHash>
#include <QRandomGenerator>
#include <QSettings>
#include <QSslConfiguration>
#include <QSslError>
#include <QUrl>
#include <QtEndian>

namespace {
constexpr quint64 MaxMessage = 8 * 1024 * 1024;
}

void Socket::connectTo(const QString &address, const QString &authorization) {
    close();
    const QUrl url(address);
    const bool secure = url.scheme() == "wss";
    if (!url.isValid() || url.host().isEmpty()) return;

    QByteArray nonce(16, 0);
    for (char &c : nonce) c = char(QRandomGenerator::global()->bounded(256));
    const QByteArray key = nonce.toBase64();
    m_accept = QCryptographicHash::hash(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11", QCryptographicHash::Sha1).toBase64();

    QByteArray path = url.path(QUrl::FullyEncoded).toUtf8();
    if (path.isEmpty()) path = "/";
    if (url.hasQuery()) path += "?" + url.query(QUrl::FullyEncoded).toUtf8();
    const int port = url.port(secure ? 443 : 80);
    QByteArray host = url.host(QUrl::FullyEncoded).toUtf8();
    if (host.contains(':')) host = "[" + host + "]";
    const QByteArray request = "GET " + path + " HTTP/1.1\r\nHost: " + host + ":" + QByteArray::number(port) +
                               "\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: " + key +
                               "\r\nAuthorization: " + authorization.toUtf8() + "\r\n\r\n";

    auto *s = new QSslSocket(this);
    m_socket = s;
    const QStringList accepted = QSettings().value("trustedCertificates").toStringList();
    connect(s, &QSslSocket::sslErrors, s, [s, accepted](const QList<QSslError> &errors) {
        QSslCertificate cert = errors.isEmpty() ? QSslCertificate() : errors.first().certificate();
        if (cert.isNull()) cert = s->peerCertificate();
        const QString print = QString::fromLatin1(cert.digest(QCryptographicHash::Sha256).toHex(':')).toUpper();
        if (!cert.isNull() && accepted.contains(print)) s->ignoreSslErrors();
    });
    connect(s, secure ? &QSslSocket::encrypted : &QSslSocket::connected, s, [s, request]() { s->write(request); });
    connect(s, &QSslSocket::readyRead, this, &Socket::read);
    connect(s, &QSslSocket::disconnected, this, &Socket::drop);
    connect(s, &QSslSocket::errorOccurred, this, [this](QAbstractSocket::SocketError) { drop(); });
    if (secure) s->connectToHostEncrypted(url.host(), quint16(port));
    else s->connectToHost(url.host(), quint16(port));
}

void Socket::drop() {
    if (!m_socket) return;
    QSslSocket *s = m_socket;
    m_socket = nullptr;
    s->disconnect(this);
    s->abort();
    s->deleteLater();
    m_buffer.clear();
    m_partial.clear();
    const bool was = m_open;
    m_open = false;
    if (was) emit openChanged();
    emit closed();
}

void Socket::close() {
    if (!m_socket) return;
    if (m_open) frame(8, {});
    if (m_socket) { m_socket->flush(); drop(); }
}

void Socket::send(const QString &text) {
    if (m_open) frame(1, text.toUtf8());
}

// a frame from client to server is always masked
void Socket::frame(int opcode, const QByteArray &payload) {
    if (!m_socket) return;
    QByteArray out;
    out.append(char(0x80 | opcode));
    const quint64 n = quint64(payload.size());
    if (n < 126) out.append(char(0x80 | n));
    else if (n < 65536) { out.append(char(0x80 | 126)); char b[2]; qToBigEndian(quint16(n), b); out.append(b, 2); }
    else { out.append(char(0x80 | 127)); char b[8]; qToBigEndian(n, b); out.append(b, 8); }
    char mask[4];
    qToBigEndian(QRandomGenerator::global()->generate(), mask);
    out.append(mask, 4);
    for (qsizetype i = 0; i < payload.size(); ++i) out.append(char(payload[i] ^ mask[i % 4]));
    m_socket->write(out);
}

void Socket::read() {
    if (!m_socket) return;
    m_buffer += m_socket->readAll();
    if (!m_open) {
        const qsizetype end = m_buffer.indexOf("\r\n\r\n");
        if (end < 0) { if (m_buffer.size() > 16384) drop(); return; }
        const QByteArray head = m_buffer.left(end);
        m_buffer.remove(0, end + 4);
        if (!head.startsWith("HTTP/1.1 101") || !head.contains(m_accept)) { drop(); return; }
        m_open = true;
        emit openChanged();
    }
    while (m_socket && m_buffer.size() >= 2) {
        const auto *d = reinterpret_cast<const uchar *>(m_buffer.constData());
        const bool last = d[0] & 0x80, masked = d[1] & 0x80;
        const int opcode = d[0] & 0x0f;
        quint64 n = d[1] & 0x7f;
        qsizetype at = 2;
        if (n == 126) { if (m_buffer.size() < 4) return; n = qFromBigEndian<quint16>(d + 2); at = 4; }
        else if (n == 127) { if (m_buffer.size() < 10) return; n = qFromBigEndian<quint64>(d + 2); at = 10; }
        if (masked || n > MaxMessage || quint64(m_partial.size()) + n > MaxMessage) { drop(); return; } // a server never masks
        if (quint64(m_buffer.size() - at) < n) return;
        const QByteArray payload = m_buffer.mid(at, qsizetype(n));
        m_buffer.remove(0, at + qsizetype(n));
        if (opcode == 8) { close(); return; }
        if (opcode == 9) { frame(10, payload); continue; }
        if (opcode == 10) continue;
        m_partial += payload;
        if (last) { const QByteArray whole = m_partial; m_partial.clear(); emit message(QString::fromUtf8(whole)); }
    }
}
