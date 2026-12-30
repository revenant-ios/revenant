# TLS on iOS 6.1.3

## The system stack

The SecureTransport of iOS 6.1.3 negotiates at most TLS 1.2. Its client contexts accept SSL 3.0 through TLS 1.2
(`printVersions` in `frameworks/Backports/tests/emulate/tlsprobe/main.c`). It offers no AES-GCM suite: the driver
`frameworks/Backports/tests/emulate/tlsprobe/tlsprobe.lua` asserts that the probe's list has none of the GCM suites.

The system stack therefore cannot reach an endpoint that needs TLS 1.3, an AEAD suite, or a root that the device
does not hold. This applies to every app that uses the system TLS.
Certificate evaluation is done by `SecTrust`.

The probe runs against the iPhone4,1 image of iOS 6.1.3, with host networking. Run it with
`xmake test -P . emulate_backports/tlsprobe`, in a project configured with `-p iphoneos -a armv7 --tests=device`.

Its handshake lines depend on the network and are not asserted; only the offline facts above are.

## The backport

- `frameworks/Backports/src/TLS` (library `TLSBackports`, `RevenantTLSEngine.m`) is a TLS engine over the `boringssl`
  package. Its suite list holds the TLS 1.3 suites and the AES-GCM and ChaCha20 suites
  (`kRevenantTLS13Suites` and `kRevenantPFSSuites` in that file).
- `frameworks/Backports/src/Security/SecureTransport/RevenantSecureTransport.m` exports the SSL functions.
  `SSLCreateContext` gives a client stream context to the engine only when `RevenantSystemTransportIsAdequate()` is
  false. That function is true when the system exports the symbol named by `REVENANT_SYSTEM_PROBE`, which defaults to
  `SecTrustGetTrustResult`. Otherwise the call goes to the system function.
- For a context that the system does not own, a function the system does not export returns its unavailable value.
  `SSLSetALPNProtocols` returns `errSecUnimplemented` in that case.
- A client context of the engine answers as Apple's library does: the session state, the peer identifier, the negotiated
  application protocol, and the settings of a server or a datagram connection. A connection whose transport ends without
  a TLS close is `errSSLClosedAbort` and the state `kSSLAborted`, so a cut answer is not taken for a whole one. The
  engine keeps the peer identifier but resumes no session.
- A server's request for a certificate is answered as Apple answers it. `SSLSetCertificate` takes an identity and the
  chain after it, before the handshake or during the pause of `kSSLSessionOptionBreakOnCertRequested`;
  `SSLCopyDistinguishedNames` gives the authorities the server named and `SSLGetClientCertificateState` what was sent.
  When both pauses are asked for, the engine reports the server's certificate first and the request second. Apple's TLS 1.2
  reports them in the other order. A caller that goes on after either pause works with both.
- TLS 1.3 accepts an RSA signature only with PSS padding, and `SecKeyRawSign` of iOS 6 has no such padding. The engine
  builds the PSS block with BoringSSL and has `SecKeyRawSign` apply the private key to it with no padding, so the key
  stays in the Security framework. A server or a client certificate with an RSA key therefore works over TLS 1.3.
- The cipher lists hold what BoringSSL has: no RC4, finite-field Diffie-Hellman or anonymous suite, and none with a
  CBC SHA-256 or SHA-384 MAC except `0xC027`. `SSLSetEnabledCiphers` and `SSLSetSessionConfig` drop the others, as Apple drops a number
  it does not know. `kSSLSessionConfig_anonymous` would leave nothing, and is `errSSLBadCipherSuite`.
- `SSLSetError` sends the alert of the error and ends the session. During the pause for the server's certificate, Apple's
  library on the Mac accepts the error and goes on; the header says it becomes an alert, and the engine does that.
- `SSLReHandshake` on a connected session is `errSecUnimplemented`: BoringSSL starts no renegotiation, and TLS 1.3 has none.
- The calls that only the Mac exports, such as `SSLSetTrustedRoots` and `SSLSetEnableCertVerify`, are not in the backport: no
  program for iOS can name them.
- `frameworks/Backports/tests/security_ssl_test.lua` runs one program against the engine and against the Secure
  Transport of the Mac, and expects the same lines from both, except the version, the cipher suite, the write before
  the server is accepted and the order of the two pauses.
