# Machlator Zink

[![Build](https://github.com/K1rAQu/Machlator-Zink/actions/workflows/build.yml/badge.svg)](https://github.com/K1rAQu/Machlator-Zink/actions/workflows/build.yml)

Desktop **OpenGL for Android**, built for [Machlator](https://github.com/K1rAQu/Machlator): the part of
[Mesa](https://mesa3d.org) that turns OpenGL into Vulkan (Zink), with EGL, as two arm64 libraries.

Mac games that draw with OpenGL need a desktop OpenGL 4.1 core or 2.1 context. Android has OpenGL ES only, so Machlator
carries these libraries in its APK. Zink draws through the same Vulkan driver the player chose for the game: the
phone's own or Turnip.

## Releases

Each [release](https://github.com/K1rAQu/Machlator-Zink/releases) is named `mesa-<version>-r<number>`; the number grows
when the same Mesa is built again with changed patches.

| File | Contents |
| --- | --- |
| `machlator-zink-<tag>.zip` | `libEGL_mesa.so`, `libgallium-<version>.so` (stripped), the licences, `zink.json` (versions and SHA-256 of every file) |
| `machlator-zink-<tag>-symbols.zip` | the same libraries unstripped, to turn the addresses of a crash log into function names |

**Machlator does not take new releases by itself.** Its repository names one release and the SHA-256 of its archive, so
an APK always holds the build that was tested. To move it to the newest one, run there:

```
python tools/zink_libs.py --update
```

## How it is built

The [Build](.github/workflows/build.yml) workflow:

- **every day** looks for a new stable Mesa on <https://archive.mesa3d.org/>, builds and releases it when there is one;
- **on a push** that changes the build, builds the newest Mesa again and releases it with the next number;
- **on a pull request** builds without a release;
- **by hand** (Actions → Build → Run workflow) builds any version.

The source is Mesa's release tarball; its signature must be one of Mesa's release maintainers (`keys/`). The compiler
is the Android NDK r27c, its checksum pinned. If a patch no longer fits a new Mesa, the build fails and the earlier
releases stay as they are.

GitHub stops the daily run of a repository with no activity for 60 days: it is turned on again on the Actions page.

### On your own computer

Linux or WSL, with meson ≥ 1.4, ninja, bison, flex, glslangValidator, pkg-config, gpg, Python 3 with mako, pyyaml and
packaging, and a Linux Android NDK (r27c is the one tested):

```sh
sh scripts/fetch_mesa.sh 26.3.2 dl
sh scripts/build.sh dl/mesa-26.3.2.tar.xz ~/android-ndk-r27c out
```

To try that build in an APK, run Machlator's `tools/build_apk.py` with `--zink-dir <the out folder>`.

## Changes to Mesa

[`patches/patch_mesa.py`](patches/patch_mesa.py) makes all of them; each has its reason there.

| File | Change |
| --- | --- |
| `zink_screen.c` | takes `vkGetInstanceProcAddr` / `vkGetDeviceProcAddr` from `MLR_ZINK_VK_GIPA` / `MLR_ZINK_VK_GDPA` (hex addresses) instead of loading the system's `libvulkan.so` |
| `platform_surfaceless.c` | Zink without a DRM render node, which an Android app has none of |
| `eglcurrent.h` | desktop OpenGL is allowed on Android |
| `eglapi.c` | EGL 1.5: Mesa's limit to 1.4 for Android 9 and older was applied to this build by mistake |

`stub/cutils/native_handle.h` is the one AOSP type Mesa's Vulkan headers name on Android and the NDK does not have.

## Licences

The scripts and patches here are [MIT](LICENSE). The libraries are Mesa and libdrm (MIT) and one file under BSL-1.0
(`src/c11/impl/threads_posix.c`); the GPL text in the parsers Bison generates comes with Bison's exception, which allows
them under any licence. Checked for 26.3.2 by the SPDX tags of every compiled source. The texts are in each archive.

This project is not affiliated with Mesa or the Khronos Group.
