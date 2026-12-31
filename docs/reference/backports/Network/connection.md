# nw_connection

`frameworks/Backports/src/Network/nw_connection.m` answers as Apple's library does. `backports/networkconnection` runs one
program (`frameworks/Backports/tests/Network/connection/main.m`) against both on a loopback server and compares what they print.

- **States.** `preparing`, then `ready`. A refused connection or a name that does not resolve is `waiting` with the error, not
  `failed`, and the sends and receives of that time end with it.
- **`nw_connection_restart`** acts only on a `waiting` connection. A change of the network path does the same.
- **`nw_connection_cancel_current_endpoint`** acts only on a `ready` connection, which becomes `failed` with `ENETDOWN`; the
  socket stays open until the connection is cancelled.
- **Cancelling** ends what is pending with `ECANCELED` and reports `cancelled`, with the last error of the connection. A forced
  cancel resets the peer.
- **The end of the peer's stream** completes the receives of that time with no error; a later receive gets `ENODATA`. The
  connection stays `ready`, because it can still send.
- **A stream has no messages**: `is_complete` is true only at its end, and `nw_connection_receive_message` waits for it. Each
  datagram is a message.

Between start and cancel the connection keeps itself alive. Its descriptor is closed after both of its dispatch sources
are cancelled.

Differs from Apple: a connection whose privacy context requires encrypted name resolution fails at once, because there is
no encrypted resolver.
