# MultipeerConnectivity on iOS 6

MultipeerConnectivityBackports supplies `MCPeerID`. The other classes of the framework are not built in this round.

## MCPeerID

`MCPeerID` (`frameworks/Backports/src/MultipeerConnectivity/MCPeerID.m`) names a peer by its display name. The name must
be from 1 to 63 UTF-8 bytes. A nil name, an empty name, a name of 64 bytes or more, and the plain `init` raise
`NSInvalidArgumentException`. The name is copied when the peer is made, and it is not trimmed. Each peer has an internal
identity that equality and hashing follow: two peers with the same name are not equal, and a decoded peer equals the
peer it was encoded from. `copy` returns the same object. The class is secure-coding compliant.

## Checked against macOS

`frameworks/Backports/tests/multipeerconnectivity_peer_test.lua` compiles `tests/MultipeerConnectivity/peer_id_main.m`
against the macOS MultipeerConnectivity framework and against the backport. The output must be equal, 45 lines. The
lines cover the name limits at 0, 1, 63 and 64 bytes, a multi-byte name at 62 and 64 bytes, names with a line break, a tab
and spaces, the nil and plain-init raises, the identity rules, the copy, and the round trip.

## Not implemented

The MultipeerConnectivity framework is absent from the iOS 6.1.3 image (checked), so each remaining class is ours to write.
For each: what it does, what the 6.1.3 image holds that we could build on (checked by export name), what we would write,
and whether an Apple server or hardware is needed.

- `MCSession`: sends data, resources and streams among connected peers, and reports their state. The 6.1.3 image exports
  GameKit's `GKSession` (checked). Whether `GKSession` joins two devices reliably on iOS 6 was not tested. We would write
  `MCSession` over it, with the peer identity and the state callbacks. It needs two devices with a radio; no Apple server.
- `MCNearbyServiceAdvertiser` and `MCNearbyServiceBrowser`: advertise a service type and find peers offering one. The 6.1.3
  image exports `NSNetService` and `NSNetServiceBrowser` from Foundation (checked), which covers discovery over the local
  network. We would write them over those, with the service type and the discovery info. No Apple server is involved.
- `MCAdvertiserAssistant` and `MCBrowserViewController`: user-interface wrappers around the advertiser, browser and
  session. They need the view controllers and the session above, and are written after those.
