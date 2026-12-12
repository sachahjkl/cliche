# HTTPS in the Linux package

Keep Trame and its Formula input together. A 4 KiB TLS handshake buffer rejected
Zipline's 4,358-byte Certificate message before the server saw the upload request.
Trame now uses Formula's verified TLS client with a 64 KiB handshake buffer and
the system trust store. Cliche needs no separate TLS library or certificate policy.
