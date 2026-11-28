# xwayland-pointer-warp-patch

A patch for Xwayland, with a script that builds it into your distribution's `xwayland` package.

## Overview

In a Wayland session, X11 apps run through Xwayland, which cannot move the real pointer.
Some apps hide the pointer during a drag and then move it, for example to where the dragged control ends up.
The pointer then reappears where the drag started instead of where the app put it.
With this patch, Xwayland asks the compositor to move the real pointer there when the app shows it again.

## Requirements

- GNOME 50 or newer; on older GNOME versions the patch has no effect. KDE Plasma 6.5 or newer may also work, but is untested.
- `build.sh` needs Ubuntu, Debian or a distribution based on them, with `dpkg-dev` and `curl` installed.

## Building and installing

```
./build.sh             # the version apt would install
./build.sh 2:24.1.14-1 # or a specific one
```

The script downloads the source package from Ubuntu's archive; on Debian, set `XWAYLAND_ARCHIVE=http://deb.debian.org/debian/pool/main/x/xwayland`.
It adds the patch, marks the version with the suffix `+patched`, and builds the packages under `build/<version>/`, logging to `build.log` there.
Installing build dependencies and the result needs root, so the script prints those commands instead of running them:

```
sudo apt-get build-dep build/<version>/xwayland-<upstream version>
sudo apt-get install --reinstall --allow-downgrades ./build/<version>/xwayland_<version>+patched_amd64.deb
```

The new Xwayland takes effect in your next session: log out and back in.
To go back to the stock package, install the distribution's version listed by `apt-cache policy xwayland`:

```
sudo apt-get install --allow-downgrades xwayland=<distribution version>
```

## Updates

The patched package is not held back: when the distribution ships a new `xwayland`, usually a security release, apt installs it and the patch is gone until you rerun `./build.sh`.
`dpkg -s xwayland | grep Version` shows whether the patched build is installed.
If a new version changes the code the patch touches, the build stops when applying it, and the patch needs updating.

## How it works

Xwayland emulates an X app's pointer warp while the cursor is hidden.
It locks the Wayland pointer, moves only X's idea of the pointer, and passes that position to the compositor as a hint.
Mutter, GNOME's compositor, leaves the real pointer where the lock began.
The patch records the last emulated position during the lock.
When the cursor shows again and the lock ends, it asks the compositor to warp the pointer there with `wp_pointer_warp_v1`.
It does nothing when the compositor lacks the protocol, when the pointer has left the window, or when the emulation ends any other way.
Mutter honours that warp only after a click in the window, and before GNOME 50 only while a mouse button is held, which is never the case after a drag.

### Coordinate scale

Mutter reads the coordinates of Xwayland's warp requests in its own surface units: in its default logical layout, X pixels divided by the highest output scale.
The patch therefore divides the warp position by the highest `wl_output` scale Xwayland has seen.
Sent unscaled, a warp would land outside the window on a scaled display, and Mutter would drop it silently.
This is wrong in Mutter's physical layout (without `scale-monitor-framebuffer`), with an Xwayland scaling override, and on compositors that read the coordinates differently.

## Upstream

Xwayland merge request [!2031](https://gitlab.freedesktop.org/xorg/xserver/-/merge_requests/2031) also adopts `wp_pointer_warp_v1`, but for every warp an X app makes.
Its maintainers hold it back because compositors may decline those warps, which would break apps that rely on the pointer-lock emulation.
This patch keeps that emulation as it is and adds only one warp, when the lock ends, so an app sees no change during the lock.
