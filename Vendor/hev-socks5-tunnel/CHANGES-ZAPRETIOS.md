# Changes made for ZapretiOS

The upstream commit is in `COMMIT`. On top of it, UDP can skip the SOCKS5 server, because tpws only takes TCP:

- **New:** `src/hev-udp-direct.c` and `.h`. One unconnected socket per app port, so one port can talk to many peers and hear from any of them. Ports 443, 80 and 53, multicast, and localhost are refused; refused ports answer "port unreachable".
- `src/hev-config.c`, `src/hev-config.h`: `socks5.udp` also takes `'direct'` and `'off'` (refuse all UDP). `misc.udp-direct-max-flows` (default 128) caps the open flows; the least recently active one goes first. `misc.udp-read-write-timeout` ends idle ones.
- `src/hev-socks5-tunnel.c`: starts, stops, and calls the above. These lines are marked `ZapretiOS`.
- `hev_socks5_tunnel_udp_reset()`: call it when the network changes.

Any other `socks5.udp` value works as upstream does. After an update from upstream, apply these again and run `tools/check-udp.sh`.
