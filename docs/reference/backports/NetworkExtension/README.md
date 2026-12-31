# NetworkExtension on iOS 6

NetworkExtensionBackports supplies the NetworkExtension value classes that iOS 6 lacks. A value class keeps its defaults,
its values, its copies and its secure coding as the macOS framework does. The VPN service behind them is not built.

## Implemented value classes

- `NEOnDemandRule` and its subclasses `NEOnDemandRuleConnect`, `NEOnDemandRuleDisconnect`, `NEOnDemandRuleIgnore` and
  `NEOnDemandRuleEvaluateConnection`, and `NEEvaluateConnectionRule`
  (`frameworks/Backports/src/NetworkExtension/NEOnDemandRule.m`). The subclass fixes the action (connect, disconnect,
  evaluate, ignore). The base class has action 0 and is instantiable. Arrays and URLs are copied when set. Equality is
  by class and by value; `hash` stays the object's identity hash, as the framework's does.
- `NEVPNProtocol`, `NEVPNProtocolIPSec`, `NEVPNProtocolIKEv2` and `NEVPNIKEv2SecurityAssociationParameters`
  (`frameworks/Backports/src/NetworkExtension/NEVPNProtocol.m`). Equality is identity, as in the framework. The subclass
  defaults are those the framework gives: IPSec and IKEv2 exclude cellular services, APNs and device communication;
  IPSec uses extended authentication and IKEv2 does not; IKEv2 has an IKE security association with lifetime 60 minutes
  and a child one with 30, and a plain security association has lifetime 10. The IKE and child associations are created
  per instance and are copied, not shared, on copy. `proxySettings` is copied on set. The secure-coding round trip keeps
  every property.

## Not checked against macOS

- `NEVPNProtocol.sliceUUID` and `NEVPNProtocolIKEv2.enableFallback` are iOS-only. They are compiled for iOS only and no
  macOS framework can compare them.
- `NEVPNIKEv2PPKConfiguration` (iOS 18) is not implemented; `ppkConfiguration` is always nil.
- The iOS SDK's header availability (for example the iOS 8 and iOS 9 introductions) is not checked on a device.

## Services not built

Each of these needs a service that iOS 6 does not provide, and none is built in this round. For each: what the service
does, what iOS 6 already has to build on, what we would write, and whether an Apple server or hardware is needed. The
iOS 6.1.3 image inventory was not checked for these names in this round.

- `NEVPNManager` and `NEVPNConnection`: they load, save and start a VPN configuration through the system's VPN service
  (the configuration is stored by the system and the tunnel runs in the kernel). iOS 6 has the SystemConfiguration
  and CFNetwork layers, not a VPN service of this kind. We would write a configuration store and a tunnel client
  (IPSec or IKEv2 negotiation over the kernel's sockets). It needs a VPN server to test against, but no Apple server.
- `NEFilterManager`, `NETunnelProvider*`, `NEAppProxy*`, `NEPacketTunnel*`, `NEDNSProxy*`: these are extensions that the
  system runs in a separate process. They need the extension host and the packet path of iOS 9 and later. We would
  have to write the host and a packet path; no Apple server is involved.
- `NEHotspotHelper` and the `NEHotspot*` classes already in the library are outside this round.

## Tests

`frameworks/Backports/tests/networkextension_ondemand_test.lua` and `frameworks/Backports/tests/networkextension_vpn_test.lua`
compile one program, `tests/NetworkExtension/ondemand_main.m` and `tests/NetworkExtension/vpn_protocol_main.m`, against
the macOS NetworkExtension framework and against the backport source. The output must be equal: 116 lines for the
on-demand rules and 297 lines for the VPN protocols. The class names are compared without the backport's `Revenant`
prefix. The program's last section raises on nil arguments, and the raised names must agree as well.
