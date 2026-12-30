# Gateway

Makes a system framework answer for what iOS 6 lacks, so that an application needs to know nothing of revenant.
`revenant-reexport` writes a copy of the device's shared cache in which a framework's own header gains a reexport
of one of revenant's libraries, so the framework answers for names it does not itself define.

- `src/`: the program. `reexport.c` finds a framework's header, its zero padding and its set of pre-jailbreak early
  images, and writes the reexport there; `support.c` holds what both the device and host builds share.
- `tests/`: the check that a reexported cache keeps the original byte for byte apart from the reexporting framework's
  own header, that a framework loaded before the jailbreak is refused, and that iOS 6.1.3 boots with the gateway
  libraries on the emulator.

The reference is in [docs/reference/gateway](../../docs/reference/gateway/README.md).
