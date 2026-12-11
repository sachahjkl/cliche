type: Fixed

**HTTPS uploads on Linux work with standard RSA and ECDSA certificates.** Updated Trame so Linux HTTPS requests use system OpenSSL (`libssl.so.3`) with OS CA verification, fixing uploads to Zipline and other public HTTPS hosts.
