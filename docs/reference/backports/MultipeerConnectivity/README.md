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
- Reliable sends are documented as "guaranteed reliable and in-order delivery"; the header says nothing about what
  `disconnect` does to data already sent (see Disconnect below).

Not measured: Apple's message size limit, its peer count enforcement beyond the constants, its encryption handshake and
certificate callback timing, and the sequence of state changes during a real session. Those need two devices.

## Protocol version 1 (ours)

Discovery: the TXT record carries the discovery info, `_d` (the display name), `_rvid` (the peer identifier, a UUID) and
`_rvv` (the protocol version, `1`). A browser ignores a record with another version or without an identifier, and it
does not list its own identifier.

Each session also listens on its own port, for mesh connections. Its port travels in the hello of an invitation and in
the accept that answers it, so the other side knows where to reach the session.

Connection: a TCP connection over IPv4 or IPv6. The advertiser listens on one dual-stack socket. Every frame is a 4-byte
big-endian length, then one type byte, then the payload. A payload is at most 16 MiB, except before a peer has been
accepted, when the hello and the invitation are at most 64 KiB. Control payloads are binary property lists, and each one
is checked against its schema before anything else happens. A frame that fails its schema, an unknown frame type, a
frame that is shorter than its identifier, and a resource data or end frame for a transfer that was never begun each
close that connection and nothing else.

- Hello (1): version `1`, peer display name (1 to 63 bytes), identifier (1 to 64 bytes), encryption preference (0 to 2),
  an optional identity flag, and the sender's mesh port (0 to 65535).
- Invite (2): the invitation context (data of at most 64 KiB, empty if none), the mesh flag (0 or 1) and, for a mesh
  invitation, the introduction secret (32 to 128 bytes).
- Accept (3): whether the connection is secure (0 or 1), the answering side's encryption preference and its mesh port.
- Decline (4): empty.
- Reliable data (5) and unreliable data (6): raw bytes.
- Stream open (7): identifier (a 32-bit number) and name (0 to 255 bytes). Stream data (8): identifier, then at most 16 KiB.
  Stream close (9): identifier.
- Resource begin (10): identifier, name (1 to 255 bytes) and size (0 to 2^40 bytes). Resource data (11): identifier, then
  at most 64 KiB. Resource end (12): identifier, and the flags `cancelled` or `failed` when the transfer did not finish.
- Goodbye (13).
- Introduce (14): up to 8 members, each with an identifier, a name, a host (0 to 64 bytes, empty allowed), a mesh port and
  an introduction secret (32 to 128 bytes).
- Resource acknowledgement (15): identifier, and the flag `failed` when the receiver does not have the resource whole.
- Stream acknowledgement (16): identifier, then a count. The count is the number of bytes the receiving app has taken from
  the stream; the value 4294967295 means the app has closed its end (see Streams).
- Heartbeat (17): empty. It says only that the sender is still there (see Connections and lifetimes).

A stream close for an unknown stream and a resource acknowledgement for an unknown transfer are ignored.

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
  handler is not implemented, the connection is accepted. A peer whose chain the app never answers is dropped after 60
  seconds.

TLS runs on the project's engine in `TLSBackports`. BoringSSL documents an SSL object as usable from one thread at a time,
so each connection makes every engine call under one lock, and its socket is non-blocking, so a read that waits for bytes
releases the lock and never holds up a write (see Connections and lifetimes).

## Mesh and its security

When a peer connects, the session introduces it to each connected member and each member to it, over the links they
already have. Each introduced pair gets its own random secret of 128 bits (32 hex digits), and the same secret goes to both
sides of that pair. Each side remembers the secret for the other peer, for 120 seconds and for at most 32 peers at a time.
It then invites the other peer's mesh port, and the invitation presents the secret with its mesh flag. The session accepts
a mesh invitation only when the identifier has an unexpired entry whose secret matches, in constant time, and it spends
that entry on success. A wrong secret is refused and leaves the entry in place, so a stranger cannot use up an
introduction; a used or expired secret is refused.

What this protects:

- A device that reaches a session's port but has not been introduced by a connected member cannot join the session. Its
  mesh invitation is closed before any data is exchanged, and the session's delegate is not told.
- A stranger cannot join by guessing: the secret is 128 bits, and a wrong guess costs one connection and leaves the entry in
  place for the introduced peer.

What it does not protect:

- The introduction travels over the introducer's link. On an encrypted link (both sides encrypted) it is confidential; on a
  plain link (`MCEncryptionNone`) anyone who can read that link can read the secret and join as the introduced peer.
- The introducer is trusted. It knows every secret it makes, so a connected member can introduce any host and port it
  chooses and can impersonate the peers it introduces.
- The host address in an introduction is used as given. It is not authenticated, and a peer reached that way is
  authenticated only by the TLS identity, and only when the app checks the certificate in
  `session:didReceiveCertificate:fromPeer:certificateHandler:`. An ephemeral identity (a session made with `initWithPeer:`)
  encrypts without authenticating.

The limits on this path: 32 remembered introductions per session, 120 seconds each, and 8 members per introduction.

## Resources

`sendResourceAtURL:withName:toPeer:withCompletionHandler:` sends the file in frames of at most 64 KiB, and it reads the next
chunk only when less than 1 MiB is queued for the connection. The progress's total is the file size, and its completed count
is the bytes the socket has accepted, so it does not run ahead of the network. The completion handler runs when the receiver
has written the whole file and acknowledged it. The name must be from 1 to 255 bytes; any other name gets
`MCErrorInvalidParameter`. When the receiver could not store the file, or it arrived short, the receiver says so and the
handler gets `MCErrorUnknown`.

Cancelling the progress cancels the transfer: the completion handler gets `MCErrorCancelled` (code 5), and the receiver is
told, so it deletes what it has. If the peer leaves before the acknowledgement, the handler gets `MCErrorNotConnected`. If
the file cannot be read, the receiver is told and the handler gets `MCErrorUnknown`.

The receiver writes the file to a new directory under the temporary directory, named `resource`. That name is ours; the
name the peer sent is only passed to the delegate, as sent, so a name such as `../x` cannot write anywhere else. The
delegate's `didFinishReceivingResourceWithName:fromPeer:atURL:withError:` gets the URL when the file arrived whole. When it
did not (the peer cancelled, the file was short or over-long, the disk failed, or the link was lost), the delegate gets an
error (`MCErrorCancelled`, `MCErrorUnknown` or `MCErrorNotConnected`), no URL, and the partial file and its directory are
deleted. A link holds at most 8 inbound transfers, and a transfer that sends more than its declared size closes the
connection.

## Streams

`startStreamWithName:toPeer:error:` returns an output stream whose bytes are sent in frames of at most 16 KiB. The sender
keeps at most one window of 64 KiB unacknowledged; when the window is full, the stream's pipe stops taking bytes, so the
app's writes return 0 and the app waits, as it does for any full stream.

The receiver hands the app an input stream at once. It keeps at most one window of bytes that the app has not yet taken,
on a thread of its own, and writes them into the pipe as the app reads. It acknowledges every count it has written. It
polls the pipe every 10 ms while bytes are pending, because a pipe reports room only while its run loop runs. The session's
reader never waits for an app, so a stream the app does not read does not hold up messages, resources or other peers.

A frame that would take the receiver beyond its window closes the connection. A link holds at most 16 inbound streams. When
the app closes its input, the receiver sends an acknowledgement with the count 4294967295, and the sender stops.

## Disconnect

`disconnect` fails the pending resources of each link with `MCErrorNotConnected`, queues the goodbye behind the data already
sent, and closes each connection when its queue has drained or after 5 seconds, whichever comes first. The peer sees the data
and then the departure. Frames from a link that is leaving are ignored.

The SDK header promises "guaranteed reliable and in-order delivery" for reliable sends and says nothing about `disconnect`.
The reliable promise is the one that applies, so data that `sendData:` accepted before `disconnect` is delivered, within the
bound. The unchanged code closed at once and lost most of 200 such messages.

## Connections and lifetimes

- A connection closes its socket when its last user is gone. `close` shuts the socket down, which wakes every reader,
  writer and handshake at once; the descriptor number is released only when the connection object is freed, so it cannot be
  reused while a user still holds the connection.
- Deadlines are enforced with `poll`, not with `SO_RCVTIMEO`. A write that makes no progress for 30 seconds fails its
  connection, so a stalled peer cannot block a writer or a resource sender forever.
- A connected side with nothing to send sends a heartbeat every 5 seconds. A side that receives nothing for 20 seconds closes
  the connection and reports the peer as not connected. Without it a phone that leaves the network without closing its
  connections would stay connected for as long as nothing is sent to it. The time Apple's framework takes is not measured.
- A session that is released closes its links and its mesh listener. An advertiser that is stopped or released closes its
  listener; the listener's accept loop checks for a stop every 200 ms and closes its descriptor when it returns.
- Frames are handed to the session queue one at a time, with the reader waiting for each to be handled. A peer cannot
  fill memory faster than the session processes its frames.
- Before a peer has been accepted, its connection has a 10-second deadline and a 64 KiB payload limit, and a listener holds at
  most 32 such connections at once. An extra connection is closed on arrival.

## Invitations and timeouts

The invitation's timeout bounds the whole exchange on the browser side: the connection, the hello and invitation, the
reply, and the encryption handshake. When it runs out, the peer is reported as not connected. An invitation to a peer the
browser has not found is ignored.

`foundPeer` comes once for a peer until `lostPeer`. Bonjour may report more addresses for a service, or the same service on a
second interface; the browser then keeps the newer service for the next invitation and tells the app nothing. A service that
leaves while its address is still being looked up is not reported.

The advertiser holds an invitation until the app answers, and for at most 60 seconds: after that the connection is closed,
and a later answer is ignored. A held invitation counts against the listener's 32 pending connections.

The browser tries every resolved address of the peer in the order Bonjour gives them, IPv4 and IPv6 alike; a refused
address is followed by the next one.

`RevenantMCSendInvitation` blocks its calling thread until the accept, the decline or the timeout. The advertiser hands an
invitation to its delegate on the main queue, so a caller that sends on the main thread waits for an answer that can only
come from that thread: a deadlock. `invitePeer` and the mesh introduction therefore send from a detached thread.

## Delegate queues

Advertiser, browser and the browser view controller callbacks run on the main queue. Session callbacks run on a private
serial queue. Stream input is read on the app's thread. `MCAdvertiserAssistant` shows one invitation at a time and declines
another that arrives while one is shown. The assistant's answer is the accept or decline the user gives its alert; until
then the invitation waits.

## Limits and choices

- Unreliable data is sent on the same TCP stream as reliable data, so it is ordered and never dropped. Apple's unreliable
  mode may drop; that difference is visible to a program.
- A peer that connects again replaces its earlier connection. An invitation accepted with a nil session is declined.
- The view controller's defaults are 1 and 8 peers, and its invitations time out after 30 seconds. Apple's defaults and
  the alert text of `MCAdvertiserAssistant` are not measured.
- `REVENANT_SETUP` hooks are not needed: the classes are ordinary Objective-C and install nothing at load.
- The limits in one place: a payload of 16 MiB (64 KiB before acceptance); a name of 63 bytes for a peer and 255 for a
  resource or stream; a secret of 128 bits; a window of 64 KiB per stream and 1 MiB per resource; 8 inbound resources and
  16 inbound streams per link; 32 pending connections per listener and 32 remembered introductions; 10 seconds before
  acceptance; 60 seconds for a held invitation and for a certificate the app has not answered; 120 seconds for an
  introduction; 5 seconds to drain at disconnect; 30 seconds without write progress.

## Tests

- `tests/multipeerconnectivity_api_test.lua` compiles `tests/MultipeerConnectivity/api_main.m` against the macOS framework
  and against the backport. The 45 lines agree: the service-type rules, the discovery-info limits, the constants and
  defaults, and the unconnected send, stream and resource errors.
- `tests/multipeerconnectivity_peer_test.lua` checks `MCPeerID` against the framework (45 lines, see above).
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
  - a three-process mesh: the advertiser and two browsers; the two browsers connect to each other through the introduction
    and exchange data;
  - a peer that leaves with a resource pending: the advertiser exits on the resource's first frame, and the browser's
    completion gets `MCErrorNotConnected` (code 1) and the peer's disconnection;
  - the connect deadline (`RevenantMCConnectAny`): an expired deadline makes no connection, and a refused address fails at
    once without waiting for the deadline.

  The connect-timeout path itself (a SYN that is never answered) is not in the suite: on the host, loopback connections
  complete or are refused at once, so a pending connect cannot be produced there.
- `tests/multipeerconnectivity_protocol_test.lua` builds `tests/MultipeerConnectivity/protocol_main.m` against the backport
  and runs each mode in its own process. Setting `REVENANT_SANITIZER` to `address` or `thread` builds it with that
  sanitizer. The modes, and what each checks:
  - `connection`: 400 frames each way over plain and TLS links with both directions in flight, in order; the descriptor is
    kept while the connection lives and freed after it.
  - `lifetime`: 25 rounds in which a session is released while its peer keeps sending; the session must be deallocated and
    the process must not crash.
  - `descriptors`: 8 rounds of advertisers, sessions and invitations after a warm-up round; the descriptor count returns to
    its start and the thread count stays within four.
  - `disconnect`: 200 reliable messages of 64 KiB sent just before `disconnect` all arrive, then the departure.
  - `frames`: a malformed frame of each type (before acceptance and after it), the two frames that are ignored when they
    name nothing known, and a good peer that connects after all of them.
  - `mesh`: an introduced pair connects; a mesh invitation with no introduction, with a wrong secret, and with a used
    secret is refused; a third peer named by an introduction connects with its secret, once.
  - `admission`: 64 silent strangers; 32 are closed on arrival and all 64 by their deadline.
  - `resource-names`: a name with parent components is written inside the transfer directory, and the delegate gets the
    name as sent.
  - `resource-interrupted`: a resource whose peer disappears is reported with an error and no URL, and its partial file is
    deleted.
  - `resource-progress`: a 64 MiB resource to a receiver that never reads: the count stays under 16 MiB after two seconds,
    and cancelling the progress gives `MCErrorCancelled`.
  - `streams`: a message is delivered while a stream the app does not read is full; the app then reads all 2 MiB; a
    sender that ignores the window is disconnected.
  - `large`: a message and a resource of more than 1 MiB arrive unchanged, in both directions.
  - `resource-refused`: the sender of a resource that did not arrive whole is told, and its completion handler gets an error.
  - `vanished`: a peer that goes silent is reported as not connected, and a quiet peer that is still there stays connected.
  - `found-once`: a second address and a second interface give no second `foundPeer`, a peer that leaves and comes back is
    lost and found once each, and a service that leaves while it resolves is not reported.
- The Bonjour tests use a service type that is new in each run, so two runs on one network do not see each other's peers.

## Verified, and where

- Host, macOS: the API oracle against Apple's framework (45 lines), the `MCPeerID` oracle (45 lines), the session suite
  (plain, default encrypted with the wire check, identities on both sides, rejected, refused, IPv6, a peer that leaves with
  a resource pending, the connect deadline, and the three-process mesh), and the protocol suite (the modes above) on
  the test host.
- Sanitizers on the host: the lifetime mode under AddressSanitizer reports the crash that the unchanged code had, a read at
  address 0x20 in the reader's block in `finishLink` (a nil session), and the changed code runs it without a report. The
  connection mode and the protocol suite run under ThreadSanitizer without a report on the changed code.
- Armv7 (iOS 6 deployment): `MultipeerConnectivityBackports` builds.

## Emulated iOS 6.1.3 runtime

Both cases run in the emulator's guest, on the loopback network. Each passed on the unchanged code, and each negative
control failed as designed.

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
  timeout did not return in 85 s, while `poll` with a 2 s timeout returned after 2 s. The library no longer uses
  `SO_RCVTIMEO` for its deadlines, so its invitation and handshake deadlines do not depend on that option.

The negative pass of `multipeer_session` crashed once in four runs before this work. The crash was a null dereference in a
session's reader block after the session had been released (see the lifetime check above), and the fix is in the
connection and session sections.

## Not verified

- Two real devices over Wi-Fi or Bluetooth PAN: no device was used.
- A peer running Apple's own framework: not possible here (see above); no session with Apple's framework was ever made.
- The connect-phase timeout path (a SYN that is never answered): no host or emulator check produces it (see Tests).
- The UI classes on a device, and the alert drawn on screen: not run on a device; the emulator checks the alert's window only.
- The `SO_RCVTIMEO` behaviour on a real iOS 6 device: not measured; the library no longer relies on it.
- Races inside BoringSSL: the library is uninstrumented there, so ThreadSanitizer cannot see them. The engine rule is taken
  from BoringSSL's documentation and enforced by the lock, not observed.
