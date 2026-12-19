#!/bin/sh
# Mesa's Zink (OpenGL over Vulkan) + EGL (surfaceless) for Android arm64.
#   sh scripts/build.sh <mesa-X.Y.Z.tar.xz> <android-ndk dir> [<output dir, default: out>]
# Linux or WSL; needs meson >= 1.4, ninja, bison, flex, glslangValidator, pkg-config, python3 with mako, yaml and
# packaging. Mesa's own wrap downloads libdrm (its hash is pinned by Mesa).
# Output: libEGL_mesa.so and libgallium-<version>.so (stripped), the licences as Mesa-*.txt, and symbols/ with the
# unstripped libraries. The tree it builds in is $ZINK_WORKDIR (default: build/), JOBS the number of compile jobs.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
TARBALL=$(realpath "$1")
NDK=$(realpath "$2")
mkdir -p "${3:-$HERE/out}" "${ZINK_WORKDIR:-$HERE/build}"
OUT=$(realpath "${3:-$HERE/out}")
WORKDIR=$(realpath "${ZINK_WORKDIR:-$HERE/build}")
TC=$NDK/toolchains/llvm/prebuilt/linux-x86_64
API=30
[ -x "$TC/bin/aarch64-linux-android$API-clang" ] || { echo "no Linux Android NDK in $NDK" >&2; exit 1; }

mkdir -p "$WORKDIR/pc"
# zlib from the NDK's sysroot.
printf 'Name: zlib\nDescription: zlib from the Android NDK\nVersion: 1.3.1\nLibs: -lz\nCflags:\n' > "$WORKDIR/pc/zlib.pc"
cat > "$WORKDIR/android-arm64.ini" <<EOF
[binaries]
c = '$TC/bin/aarch64-linux-android$API-clang'
cpp = '$TC/bin/aarch64-linux-android$API-clang++'
ar = '$TC/bin/llvm-ar'
strip = '$TC/bin/llvm-strip'
pkg-config = '$(command -v pkg-config)'

[properties]
pkg_config_libdir = ['$WORKDIR/pc']

[built-in options]
c_args = ['-fPIC', '-I$HERE/stub']
cpp_args = ['-fPIC', '-I$HERE/stub']
c_link_args = ['-static-libstdc++', '-llog', '-lsync']
cpp_link_args = ['-static-libstdc++', '-llog', '-lsync']

[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8'
endian = 'little'
EOF

cd "$WORKDIR"
SRC=$(basename "$TARBALL" .tar.xz)
rm -rf "$SRC"
tar xf "$TARBALL"
cd "$SRC"
python3 -I "$HERE/patches/patch_mesa.py" .
meson subprojects download libdrm
meson setup build --cross-file "$WORKDIR/android-arm64.ini" --wrap-mode=nodownload \
  -Dallow-fallback-for=libdrm -Dlibdrm:default_library=static \
  -Dbuildtype=release -Db_ndebug=true \
  -Dplatforms= -Degl=enabled -Dglx=disabled -Dgbm=disabled \
  -Dopengl=true -Dgles1=disabled -Dgles2=enabled -Degl-lib-suffix=_mesa -Dgles-lib-suffix=_mesa \
  -Dgallium-drivers=zink -Dvulkan-drivers= \
  -Dllvm=disabled -Dxmlconfig=disabled -Dzstd=disabled -Dlibunwind=disabled \
  -Dvalgrind=disabled -Dandroid-libbacktrace=disabled -Dlmsensors=disabled \
  -Dbuild-tests=false -Dtools=
ninja -C build ${JOBS:+-j"$JOBS"}

rm -rf "$OUT"/*.so "$OUT"/*.txt "$OUT/symbols"
mkdir -p "$OUT/symbols"
for lib in build/src/egl/libEGL_mesa.so build/src/gallium/targets/dri/libgallium-*.so; do
  cp "$lib" "$OUT/symbols/"
  "$TC/bin/llvm-strip" --strip-unneeded -o "$OUT/$(basename "$lib")" "$lib"
done
# The licences of what is compiled in: MIT (Mesa, libdrm) and BSL-1.0 (src/c11/impl/threads_posix.c); the GPL texts in
# Bison's generated parsers carry Bison's exception. Checked for 26.3.2 by the SPDX tags of compile_commands.json.
cp docs/license.rst "$OUT/Mesa-license.txt"
cp licenses/MIT "$OUT/Mesa-MIT.txt"
cp licenses/BSL-1.0 "$OUT/Mesa-BSL-1.0.txt"
ls -l "$OUT"
