# Gateway

Makes a system framework answer for what iOS 6 lacks, so that an application needs to know nothing of revenant.
`revenant-cache` writes a new shared cache from the device's own, with revenant's libraries in it.

- `src/`: the program: `extend.c` lays out and writes the cache, `exports.c` reads and writes export lists,
  `original.c` checks the device's cache against its signature and restores it, `slides.c` reads the slide information.
- `tests/`: the export list test, and the check of a new cache against the original.

The reference is in [docs/reference/gateway](../../docs/reference/gateway/README.md).
