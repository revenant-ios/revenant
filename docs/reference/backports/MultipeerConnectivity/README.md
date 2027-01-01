# MultipeerConnectivity on iOS 6

MultipeerConnectivityBackports supplies the classes of the MultipeerConnectivity framework that iOS 7 programs use:
`MCPeerID`, `MCSession`, `MCNearbyServiceAdvertiser`, `MCNearbyServiceBrowser`, `MCAdvertiserAssistant` and
`MCBrowserViewController`, with the constants and `MCErrorDomain`. The framework is absent from the iOS 6.1.3 image
(checked), so these classes are ours. They carry peers over Bonjour discovery and TCP connections of our own protocol.

## What iOS 6 can carry

iOS 6 has Bonjour over infrastructure Wi-Fi and over Bluetooth PAN. It has no peer-to-peer Wi-Fi (AWDL): the peer-to-peer
link that Apple's framework uses on iOS 7 and later is not there. Two iOS 6 devices find each other only when Bonjour
reaches them, so they must share an infrastructure network or a PAN. Nothing here works over Bluetooth alone.

## Wire compatibility with Apple

Not achieved, and it is not achievable from what is public. Apple publishes the API, not the protocol: the invitation,
handshake and data formats are not documented. The measurements below show the Bonjour side only, and no session was
ever established between Apple peers in this work, so there is no traffic to study. Our peers speak protocol version 1
of our own, announced in the discovery record as `_rvv=1`, so a future version can be told apart. An iOS 7 peer running
Apple's framework will not talk to these classes.

## MCPeerID

`MCPeerID` (`frameworks/Backports/src/MultipeerConnectivity/MCPeerID.m`) names a peer by its display name. The name must
be from 1 to 63 UTF-8 bytes. A nil name, an empty name, a name of 64 bytes or more, and the plain `init` raise
`NSInvalidArgumentException`. The name is copied when the peer is made, and it is not trimmed. Each peer has an internal
identity that equality and hashing follow: two peers with the same name are not equal, and a decoded peer equals the
peer it was encoded from. `copy` returns the same object. The class is secure-coding compliant.

## Measured on macOS

These facts come from Apple's framework on macOS 27, with programs of ours on this Mac. They are the oracle for the
host tests.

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
- Peer names: 1 to 63 bytes (see `MCPeerID` below). Two peers with the same name are not equal.
- Constants: `kMCSessionMinimumNumberOfPeers` is 2 and `kMCSessionMaximumNumberOfPeers` is 8. `MCErrorDomain` is the string
  `MCSession`. Send modes: reliable 0, unreliable 1. Encryption preferences: optional 0, required 1, none 2. Error codes:
  unknown 0, not connected 1, invalid parameter 2, unsupported 3, timed out 4, cancelled 5, unavailable 6.
- `initWithPeer:` uses the encryption preference required (1). `initWithPeer:securityIdentity:encryptionPreference:` keeps
  the preference given.
- Errors without a connection: `sendData` to an unconnected peer fails with code 1 and the description
  `Peers (` then the quoted names then `) not connected`. `sendData` to no peers, or with an empty peer list, fails with
  code 2 and `Invalid peerIDs parameter.`. `startStreamWithName:toPeer:error:` to an unconnected peer returns nil with
  code 0. `sendResourceAtURL:` to an unconnected peer calls its completion handler with code 1, also when the file does
  not exist.
- Delegate threads: the browser's `foundPeer` and `lostPeer` and the advertiser's invitation callback run on the main
  thread when the main run loop drives them. The session's state callback ran on a background thread (one measurement,
  when an invitation timed out).
- Invitation timeout: one run with a 60-second timeout reported the disconnection at about 64 seconds.
- Two processes on this Mac (and one process holding both sides): discovery works, the invitation is sent, and no
  invitation reaches the advertiser; nothing connects. The same holds for a bundled app.

Not measured: Apple's message size limit, its peer count enforcement beyond the constants, its encryption handshake and
certificate callback timing, and the sequence of state changes during a real session. Those need two devices.

## Protocol version 1 (ours)

Discovery: the TXT record carries the discovery info, `_d` (the display name), `_rvid` (the peer identifier, a UUID) and
`_rvv` (the protocol version, `1`). A browser ignores a record with another version or without an identifier, and it
does not list its own identifier.

Connection: a TCP connection to the advertiser's listening port. Every frame is a 4-byte big-endian length, then one
type byte, then the payload. The payload limit is 16 MiB. Control payloads are binary property lists.

- Hello (1): version, peer display name and identifier, encryption preference, whether the sender has an identity.
- Invite (2): the invitation context (empty if none). The timeout is the browser's own; nothing is sent for it.
- Accept (3): whether the connection is secure, and the advertiser's encryption preference.
- Decline (4).
- Reliable data (5) and unreliable data (6): raw bytes.
- Stream open (7, a property list with an identifier and a name), stream data (8), stream close (9): identifier then bytes.
- Resource begin (10, identifier, name, size), resource data (11, identifier then bytes), resource end (12, identifier).
- Goodbye (13).

## Encryption

The decision is made from both preferences and whether the advertiser (the TLS server) has an identity, in
`RevenantMCDecideSecurity`:

- If either side is none, the connection is plain unless the other side requires encryption, in which case it is refused.
- If either side requires encryption, the connection is TLS when the advertiser has an identity and is refused otherwise.
- If both are optional, the connection is TLS when the advertiser has an identity and plain otherwise.

The browser checks the advertiser's answer against its own preference, so a required side never accepts plain traffic.
TLS runs on the project's TLS engine (`TLSBackports`). The advertiser presents its identity from `securityIdentity`; the
browser's identity is not used. The browser pauses the handshake when the server's chain arrives, and the session calls
`session:didReceiveCertificate:fromPeer:certificateHandler:` with the chain. The handshake completes only when the handler
accepts; a refusal closes the connection. Without encryption the handler receives nil, as Apple's header says. If the
handler is not implemented the connection is accepted.

## Delegate queues

Advertiser, browser and the browser view controller callbacks run on the main queue. Session callbacks run on a private
serial queue, as measured for the state callback. `MCAdvertiserAssistant` shows one invitation at a time and declines
another that arrives while one is shown.

## Limits and choices

- Unreliable data is sent on the same TCP stream as reliable data, so it is ordered and never dropped. Apple's unreliable
  mode may drop; that difference is visible to a program.
- IPv4 only. The listener binds every IPv4 address; the browser connects to the first IPv4 address of a resolved service.
- A peer that connects again replaces its earlier connection. An invitation accepted with a nil session is declined.
- The resource completion handler fires when the last chunk is queued, not when the peer has it.
- Stopping the advertiser closes the listener on a best-effort basis.
- Invitations have no timeout on the advertiser side.
- The view controller's defaults are 1 and 8 peers, and its invitations time out after 30 seconds. Apple's defaults and
  the alert text of `MCAdvertiserAssistant` are not measured.
- `invitePeer:` for a peer the browser has not found is ignored; Apple's behaviour there is not measured.
- `REVENANT_SETUP` hooks are not needed: the classes are ordinary Objective-C and install nothing at load.

## Measured on this Mac: what the tests show

- `tests/multipeerconnectivity_api_test.lua` compiles `tests/MultipeerConnectivity/api_main.m` against the macOS framework
  and against the backport. The 45 lines agree: the service-type rules, the discovery-info limits, the constants and
  defaults, and the unconnected send, stream and resource errors.
- `tests/multipeerconnectivity_session_test.lua` runs two processes of the backport on this Mac (`session_main.m`). Discovery
  is through Bonjour, and the invitation goes to the advertiser's port over loopback, because on this Mac a connection to
  the machine's own LAN address completes but never reaches the accepting listener (measured with a plain C listener:
  loopback accepts, the LAN address does not). The four modes agree with the expected lines: plain, encrypted with an
  identity (the browser sees the server's one certificate), rejected by the browser's certificate handler (the
  advertiser never connects), and refused (required encryption without an identity: the browser sees a decline and no
  plain fallback).
- `MCPeerID` is checked by `tests/multipeerconnectivity_peer_test.lua` (45 lines, see the section above).

## Not verified

- The iOS 6.1.3 emulator run with a negative control: not done. The emulator checkout is not on this Mac, and it has to be
  built first. The plan is the same two-process test over loopback inside the guest, with a negative case.
- Any device. The armv7 build of `MultipeerConnectivityBackports` succeeds; the TLS path, Bonjour on infrastructure Wi-Fi
  and Bluetooth PAN, and the UI classes have not run on iOS 6.
- The UI classes have no test. They are compiled for armv7 only.
- Invitation over the resolved Bonjour address: the session test passes its address explicitly, for the reason above.
