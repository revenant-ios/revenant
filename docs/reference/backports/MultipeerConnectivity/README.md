# MultipeerConnectivity on iOS 6

MultipeerConnectivityBackports supplies the classes of the MultipeerConnectivity framework that iOS 7 programs use:
`MCPeerID`, `MCSession`, `MCNearbyServiceAdvertiser`, `MCNearbyServiceBrowser`, `MCAdvertiserAssistant` and
`MCBrowserViewController`, with the constants and `MCErrorDomain`. The framework is absent from the iOS 6.1.3 image
(checked), so these classes are ours. They find peers over Bonjour and carry data over TCP connections of our own
protocol.

## What iOS 6 can carry

iOS 6 has Bonjour over infrastructure Wi-Fi and over Bluetooth PAN. It has no peer-to-peer Wi-Fi (AWDL), which Apple's
framework uses on iOS 7 and later. Two iOS 6 devices find each other only when Bonjour reaches them, so they must share
an infrastructure network or a PAN. Bluetooth alone is not enough.

## Wire compatibility with Apple

Not achieved, and not achievable from what is public. Apple publishes the API, not the protocol: the invitation,
handshake and data formats are not documented, and the measurements below were made on Apple's framework running on
macOS, where no session between two Apple peers was ever established. So there is no traffic to study. Our peers speak
protocol version 1 of our own, announced in the discovery record as `_rvv=1`. An iOS 7 peer running Apple's framework
does not talk to these classes.

## MCPeerID

`MCPeerID` (`frameworks/Backports/src/MultipeerConnectivity/MCPeerID.m`) names a peer by its display name. The name must
be from 1 to 63 UTF-8 bytes. A nil name, an empty name, a name of 64 bytes or more, and the plain `init` raise
`NSInvalidArgumentException`. The name is copied when the peer is made, and it is not trimmed. Each peer has an internal
identity that equality and hashing follow: two peers with the same name are not equal, and a decoded peer equals the
peer it was encoded from. `copy` returns the same object. The class is secure-coding compliant.

## Measured on Apple's framework (macOS)

These facts come from Apple's framework on macOS 27, used from programs of ours. They are the oracle for the host tests.

- Bonjour: the service type is published as `_<type>._tcp.`. The instance name is a random 13-character string of
  lowercase letters and digits, not the display name. The host is a random `.local` name and the port is random. The TXT
  record holds the discovery info entries, and the display name under the key `_d`. So the display name is visible to
  anyone browsing the type.
- Service type: 1 to 15 characters, each a letter, a digit or a hyphen, with at least one letter, and no hyphen at the
  start, at the end or doubled. Uppercase is accepted; an underscore, a digit-only name or an empty name raises
  `NSInvalidArgumentException`.
- Discovery info: each entry, key plus `=` plus value, must be at most 254 bytes (a key of 252 bytes with a one-byte value
  passes, 253 fails; the same for the value). Over-long entries raise. A total size of 300 entries of 100 bytes is not
  refused when advertising starts.
- Constants: `kMCSessionMinimumNumberOfPeers` is 2 and `kMCSessionMaximumNumberOfPeers` is 8. `MCErrorDomain` is the string
  `MCSession`. Send modes: reliable 0, unreliable 1. Encryption preferences: optional 0, required 1, none 2. Error codes:
  unknown 0, not connected 1, invalid parameter 2, unsupported 3, timed out 4, cancelled 5, unavailable 6.
- `initWithPeer:` uses the encryption preference required (1), with no identity.
- Errors without a connection: `sendData` to an unconnected peer fails with code 1 and the description
  `Peers (` then the quoted names then `) not connected`. `sendData` to no peers, or with an empty peer list, fails with
  code 2 and `Invalid peerIDs parameter.`. `startStreamWithName:toPeer:error:` to an unconnected peer returns nil with
  code 0. `sendResourceAtURL:` to an unconnected peer calls its completion handler with code 1, also when the file does
  not exist.
- Delegate threads: the browser's `foundPeer` and `lostPeer` and the advertiser's invitation callback run on the main
  thread when the main run loop drives them. The session's state callback ran on a background thread (one measurement,
  when an invitation timed out).
- Invitation timeout: one run with a 60-second timeout reported the disconnection at about 64 seconds.
- Two processes on one macOS machine, and one process holding both sides: discovery works and the invitation is sent, but
  no invitation reaches the advertiser and nothing connects.

Not measured: Apple's message size limit, its peer count enforcement beyond the constants, its encryption handshake and
certificate callback timing, and the sequence of state changes during a real session. Those need two devices.

## Protocol version 1 (ours)

Discovery: the TXT record carries the discovery info, `_d` (the display name), `_rvid` (the peer identifier, a UUID) and
`_rvv` (the protocol version, `1`). A browser ignores a record with another version or without an identifier, and it
does not list its own identifier.

Each session also listens on its own port, for mesh connections. Its port travels in the hello of an invitation and in
the accept that answers it, so the other side knows where to reach the session.

Connection: a TCP connection over IPv4 or IPv6. The advertiser listens on one dual-stack socket. Every frame is a 4-byte
big-endian length, then one type byte, then the payload. The payload limit is 16 MiB. Control payloads are binary
property lists.

- Hello (1): version, peer display name and identifier, encryption preference, whether the sender has an identity, and
  the sender's mesh port.
- Invite (2): the invitation context (empty if none) and whether this is a mesh connection.
- Accept (3): whether the connection is secure, the answering side's encryption preference and its mesh port.
- Decline (4).
- Reliable data (5) and unreliable data (6): raw bytes.
- Stream open (7, a property list with an identifier and a name), stream data (8), stream close (9): identifier then bytes.
- Resource begin (10, identifier, name, size), resource data (11, identifier then bytes), resource end (12, identifier).
- Goodbye (13).
- Introduce (14): the other connected peers, each with its identifier, name, host and mesh port.
- Resource acknowledgement (15, identifier).

## Encryption

`MCEncryptionRequired` and `MCEncryptionOptional` use TLS through `TLSBackports`; `MCEncryptionNone` does not. The decision
from both preferences, in `RevenantMCDecideSecurity`:

- If either side is none, the connection is plain unless the other side requires encryption, in which case it is refused.
- Otherwise the connection is TLS.

A side that requires encryption never accepts plain traffic: the browser checks the advertiser's answer against its own
preference.

The identities:

- The server side of the TLS connection (the advertiser, or the side that accepted a mesh connection) presents its
  session's identity. With no identity it presents an ephemeral self-signed P-256 certificate, made in memory for that one
  handshake: no keychain, no file. So a session made with `initWithPeer:` encrypts without authenticating. Apple's
  framework is described as behaving the same way; that is not measured here.
- The client side presents its session's identity when it has one. The server requests the client's certificate without
  requiring it, so a session without an identity sends none.
- The handshake pauses when the peer's chain arrives. The session then calls
  `session:didReceiveCertificate:fromPeer:certificateHandler:` on both sides with the peer's chain, or with nil when the
  peer sent no certificate. The handshake completes only when the handler accepts; a refusal closes the connection. If the
  handler is not implemented, the connection is accepted.

TLS runs on the project's engine in `TLSBackports`, which can now generate the ephemeral identity and request the peer's
certificate (see the TLS reference).

## Mesh

When a session's peers are connected to it, the session introduces them to each other. A peer that receives an
introduction for a peer it is not connected to connects to that peer's session port, with an invitation marked as a mesh
connection. The session that receives it accepts without asking its delegate, using the same encryption rules. Two
connections between the same pair of peers can form at once; the one initiated by the peer with the smaller identifier is
kept on both sides, and the other is closed.

The introduction is sent to each new peer, so a peer joined through another peer still reaches everyone.

## Resources

`sendResourceAtURL:withName:toPeer:withCompletionHandler:` calls its completion handler when the receiver has written the
whole file and acknowledged it. If the peer leaves before the acknowledgement, the handler gets `MCErrorNotConnected`.
Progress counts the bytes queued for sending. If a connection is replaced by a duplicate (see Mesh), its pending resources
fail the same way.

## Invitations and timeouts

The invitation's timeout bounds the whole exchange on the browser side: the connection, the hello and invitation, the
reply, and the encryption handshake. When it runs out, the peer is reported as not connected. An invitation to a peer the
browser has not found is ignored.

The browser tries every resolved address of the peer in the order Bonjour gives them, IPv4 and IPv6 alike; a refused
address is followed by the next one.

`RevenantMCSendInvitation` blocks its calling thread until the accept, the decline or the timeout. The advertiser hands an
invitation to its delegate on the main queue, so a caller that sends on the main thread waits for an answer that can only
come from that thread: a deadlock. `invitePeer` and the mesh introduction therefore send from a detached thread.

## Delegate queues

Advertiser, browser and the browser view controller callbacks run on the main queue. Session callbacks run on a private
serial queue. `MCAdvertiserAssistant` shows one invitation at a time and declines another that arrives while one is shown.
The assistant's answer is the accept or decline the user gives its alert; until then the invitation waits.

## Limits and choices

- Unreliable data is sent on the same TCP stream as reliable data, so it is ordered and never dropped. Apple's unreliable
  mode may drop; that difference is visible to a program.
- A peer that connects again replaces its earlier connection. An invitation accepted with a nil session is declined.
- Invitations have no timeout on the advertiser side; a held invitation stays open until its handler is called.
- Stopping the advertiser closes its listener when the accept loop next returns.
- The view controller's defaults are 1 and 8 peers, and its invitations time out after 30 seconds. Apple's defaults and
  the alert text of `MCAdvertiserAssistant` are not measured.
- `REVENANT_SETUP` hooks are not needed: the classes are ordinary Objective-C and install nothing at load.

## Tests

- `tests/multipeerconnectivity_api_test.lua` compiles `tests/MultipeerConnectivity/api_main.m` against the macOS framework
  and against the backport. The 45 lines agree: the service-type rules, the discovery-info limits, the constants and
  defaults, and the unconnected send, stream and resource errors.
- `tests/multipeerconnectivity_session_test.lua` runs our processes on the test host: `session_main.m` in the advertiser and
  browser roles. Discovery is through Bonjour. Each invitation is sent to the loopback address with the advertiser's port,
  and an IPv4 address that refuses is tried before the IPv6 loopback address. The cases:
  - plain;
  - the default session (`initWithPeer:`) both sides, encrypted, with the bytes that cross a relay between the processes
    checked: the payload words are absent and a TLS handshake record is present;
  - identities on both sides (each side's certificate handler receives one certificate);
  - the browser rejecting the advertiser's certificate;
  - required encryption against none, refused;
  - the IPv6 case;
  - a three-process mesh: the advertiser and two browsers; the two browsers connect to each other and exchange data;
  - a peer that leaves with a resource pending: the advertiser exits on the resource's first frame, and the browser's
    completion gets `MCErrorNotConnected` (code 1) and the peer's disconnection;
  - the connect deadline (`RevenantMCConnectAny`): an expired deadline makes no connection, and a refused address fails at
    once without waiting for the deadline.

  The connect-timeout path itself (a SYN that is never answered) is not in the suite: on the host, loopback connections
  complete or are refused at once, so a pending connect cannot be produced there.
- `tests/multipeerconnectivity_peer_test.lua` checks `MCPeerID` against the framework (45 lines, see above).

## Verified, and where

- Host, macOS: the API oracle against Apple's framework (45 lines), the `MCPeerID` oracle (45 lines), and the session
  suite (the plain, default encrypted with the wire check, identities on both sides, rejected, refused, IPv6, a peer that
  leaves with a resource pending, the connect deadline, and the three-process mesh) on the test host.
- Armv7 (iOS 6 deployment): `MultipeerConnectivityBackports` builds.

## Emulated iOS 6.1.3 runtime

Both cases run in the emulator's guest, on the loopback network. Each passes, and each negative control fails as designed.

- `multipeer_ui`: the browser view controller's abort was not in the view controller or its navigation bar. The runtime app
  does not run `UIApplicationMain`, so GraphicsServices is not initialised, and the first font the case created (the
  font-cascade wrapper's `systemFontOfSize:`) reached CoreFoundation's instance creation, which halted. The UI cases that
  pass call `revenant_text_host()` (UIKit plus `GSInitialize`) first; the case now does too. Two more limits of the runtime
  shape the check: UIApplication does not register the case's windows (`windows` stays empty), so an alert cannot be found
  through the window list, and `UIAlertView`'s fade-in never completes, so `visible` stays NO. The check therefore takes the
  assistant's alert and requires it to be attached to a window and not hidden. That shows the alert is in the window
  hierarchy, not that pixels are drawn.
- `multipeer_session`: the case ran the synchronous invitation on the main thread. The advertiser delivers the invitation on
  the main queue, so the guest waited on the main thread for an accept that the main thread had to send. The case now sends
  from a background queue, as `invitePeer` does. The emulator also does not honour `SO_RCVTIMEO`: a `recv` with a 2 s
  timeout did not return in 85 s, while `poll` with a 2 s timeout returned after 2 s. A silent peer therefore is not timed
  out on the emulator, because the library's invitation read deadline relies on that option. The library is unchanged here;
  the emulator's socket option is the gap, in `revenant-ios/emulator`, not in this repository.

Open, in `multipeer_session`: in one of four runs of the final code (the pass with the background invitation), the negative
pass crashed with SIGSEGV in `-[MCSession certifyLink:]` on a session queue block, before its first check, after the
positive pass had passed every check. Three other runs of the same code did not crash, and a run with extra prints on
attach, certify and close did not reproduce it. Its cause is not established.

## Not verified

- Two real devices over Wi-Fi or Bluetooth PAN: no device was used.
- A peer running Apple's own framework: not possible here (see above); no session with Apple's framework was ever made.
- The connect-phase timeout path (a SYN that is never answered): no host or emulator check produces it (see Tests).
- Mesh duplicates under load, and the session crash above: not explained, not reproduced on demand.
- The UI classes on a device, and the alert drawn on screen: not run on a device; the emulator checks the alert's window only.
- The `SO_RCVTIMEO` behaviour on a real iOS 6 device: not measured; only the emulator was probed.
