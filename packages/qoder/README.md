# Qoder

## AppArmor on Linux

Linux hosts that use AppArmor to restrict unprivileged user namespaces may
require an application profile for Qoder's Chromium sandbox. Ubuntu 24.04
enables this restriction by default; other distributions can apply a similar
policy.
Both Qoder editions ship a profile for their executable in the Nix store.
On Ubuntu 24.04, an administrator can enable it from this flake as follows:

```sh
pkg=qoder # Use qoder-cn for the CN edition.
out=$(nix build --no-link --print-out-paths ".#$pkg")
sudo install -m 0644 "$out/etc/apparmor.d/$pkg-nix" "/etc/apparmor.d/$pkg-nix"
sudo apparmor_parser --replace "/etc/apparmor.d/$pkg-nix"
```

Repeat after an update that changes the store path. Ubuntu loads the installed
profile from `/etc/apparmor.d` on subsequent boots. On other distributions, use
the host's AppArmor policy loader and check that it supports the profile's ABI. Hosts that already permit
unprivileged user namespaces can launch Qoder directly.
