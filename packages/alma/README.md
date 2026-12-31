# alma

AI agent harness and the GUI client for herdr.

`alma` is the desktop app; the bundled `alma-server` (Go + Node) runs next to
it and serves the UI.

## Self-updates

The upstream package ships an `app-update.yml` feed and can replace itself in
place. Nix removes the feed file, so the built-in updater has nothing to
poll, and the store is read-only anyway. Nix owns updates.

## LAN direct (phone app)

Alma's phone app can talk to the desktop straight over the LAN instead of
through the relay: the server listens on TCP **23019** (falling back to an
ephemeral port when 23019 is in use) at `/__alma_e2e__`, a WebSocket E2E
tunnel. The listener starts when Alma applies its mobile-relay settings with
`mobileRelay.e2eEncryption` on, and it binds all interfaces, so a firewall
that blocks incoming connections (NixOS's does by default) has to allow it:

```nix
networking.firewall.allowedTCPPorts = [ 23019 ];
```

The handshake authenticates with the 256-bit pairing code; an unpaired peer
gets no further than `hi`. The same listener also offers the machine's public
IPv6 address and a UPnP-mapped public IPv4 to the phone so it can dial
directly away from home — set `ALMA_NO_UPNP=1` in the app's environment to
turn the UPnP mapping off.
