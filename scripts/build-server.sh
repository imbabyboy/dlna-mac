#!/bin/bash
# Собирает minidlnad (arm64 + x86_64) со статически вшитыми библиотеками → vendor/out/minidlnad.
#   scripts/build-server.sh            всё с нуля (~2 минуты)
#   scripts/build-server.sh --server   только minidlna поверх уже собранных библиотек
# Снаружи остаются только системные библиотеки macOS, поэтому Homebrew пользователю не нужен.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/vendor/src"
MIN=12.0
ONLY_SERVER="${1:-}"
JOBS=$(( $(sysctl -n hw.ncpu) / 2 + 1 ))
export MACOSX_DEPLOYMENT_TARGET=$MIN

# Исходники в git не лежат: качаем с официальных адресов и сверяем с SHA256SUMS.
fetch() { [ -f "$SRC/$1" ] || curl -fsSL -o "$SRC/$1" "$2"; }
fetch minidlna.tgz https://downloads.sourceforge.net/project/minidlna/minidlna/1.3.3/minidlna-1.3.3.tar.gz
fetch ffmpeg.txz https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz
fetch jpeg.tgz https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.1.0/libjpeg-turbo-3.1.0.tar.gz
fetch exif.txz https://github.com/libexif/libexif/releases/download/v0.6.25/libexif-0.6.25.tar.xz
fetch id3tag.tgz https://codeberg.org/tenacityteam/libid3tag/archive/0.16.3.tar.gz
fetch ogg.txz https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.xz
fetch vorbis.txz https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.xz
fetch flac.txz https://downloads.xiph.org/releases/flac/flac-1.5.0.tar.xz
(cd "$SRC" && shasum -a 256 -c SHA256SUMS >/dev/null)

build_arch() {
  local arch=$1 W="$ROOT/vendor/work/$1" cpu=$1
  [ "$arch" = arm64 ] && cpu=aarch64
  local PFX="$W/prefix" LOG="$W/log"
  [ "$ONLY_SERVER" = --server ] || rm -rf "$W"
  mkdir -p "$PFX/lib" "$PFX/include" "$LOG"
  export CC="clang -arch $arch" CXX="clang++ -arch $arch"
  export CFLAGS="-O2 -mmacosx-version-min=$MIN -I$PFX/include" LDFLAGS="-arch $arch -mmacosx-version-min=$MIN -L$PFX/lib"
  export PKG_CONFIG_LIBDIR="$PFX/lib/pkgconfig"
  if [ "$ONLY_SERVER" != --server ]; then build_libs || return 1; fi

  rm -rf "$W/minidlna"; mkdir -p "$W/minidlna"; tar xf "$SRC/minidlna.tgz" -C "$W/minidlna" --strip-components 1
  ( cd "$W/minidlna"
    patch -p1 < "$ROOT/vendor/patches/ffmpeg7.patch"
    patch -p1 < "$ROOT/vendor/patches/macos.patch"
    patch -p1 < "$ROOT/vendor/patches/control.patch"
    export LIBS="-lavformat -lavcodec -lswresample -lavutil -lvorbis -logg -lFLAC -lid3tag -lexif -ljpeg -lsqlite3 -lz -liconv -lm"
    ./configure --host="$cpu-apple-darwin" --disable-nls
    make -j4 minidlnad ) >"$LOG/minidlna" 2>&1 || { echo "[$arch] minidlna не собралась: $LOG/minidlna"; return 1; }
  echo "[$arch] готово"
}

# Вызывается из build_arch и пользуется её переменными.
build_libs() {
  local a
  for a in "$SRC"/*.t*; do
    local n; n=$(basename "$a"); mkdir -p "$W/${n%%.*}"; tar xf "$a" -C "$W/${n%%.*}" --strip-components 1
  done
  local AC=(--host="$cpu-apple-darwin" --prefix="$PFX" --disable-shared --enable-static)
  local CM=(-DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=$MIN
    -DCMAKE_INSTALL_PREFIX="$PFX" -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5)

  ( cd "$W/jpeg"; cmake -S . -B b "${CM[@]}" -DENABLE_SHARED=OFF -DWITH_SIMD=OFF -DWITH_TURBOJPEG=OFF; cmake --build b -j4 --target install ) >"$LOG/jpeg" 2>&1 & local p1=$!
  ( cd "$W/exif"; ./configure "${AC[@]}" --disable-nls --disable-docs; make -j4 install ) >"$LOG/exif" 2>&1 & local p2=$!
  ( cd "$W/id3tag"; cmake -S . -B b "${CM[@]}"; cmake --build b -j4 --target install ) >"$LOG/id3tag" 2>&1 & local p3=$!
  ( cd "$W/ogg"; ./configure "${AC[@]}"; make -j4 install
    cd "$W/vorbis"; sed -i '' 's/-force_cpusubtype_ALL//g' configure; ./configure "${AC[@]}" --with-ogg="$PFX" --disable-oggtest; make -j4 install ) >"$LOG/vorbis" 2>&1 & local p4=$!
  ( cd "$W/flac"; ./configure "${AC[@]}" --disable-ogg --disable-programs --disable-examples --disable-cpplibs --disable-doxygen-docs; make -j4 install ) >"$LOG/flac" 2>&1 & local p5=$!
  ( cd "$W/ffmpeg"; unset CFLAGS LDFLAGS
    ./configure --prefix="$PFX" --arch="$cpu" --target-os=darwin --enable-cross-compile --cc="$CC" \
      --extra-cflags="-mmacosx-version-min=$MIN" --extra-ldflags="-mmacosx-version-min=$MIN" \
      --disable-x86asm --disable-autodetect --enable-zlib --disable-programs --disable-doc --disable-debug --disable-network \
      --disable-avdevice --disable-avfilter --disable-swscale --disable-postproc \
      --disable-encoders --disable-muxers --disable-filters --disable-protocols --enable-protocol=file
    make -j"$JOBS" install ) >"$LOG/ffmpeg" 2>&1 & local p6=$!
  local p bad=0
  for p in $p1 $p2 $p3 $p4 $p5 $p6; do wait "$p" || bad=1; done
  [ $bad = 0 ] || { echo "[$arch] библиотека не собралась, логи: $LOG"; return 1; }
}

rm -rf "$ROOT/vendor/out"; mkdir -p "$ROOT/vendor/out"
build_arch arm64 & A=$!
build_arch x86_64 & B=$!
r=0; wait $A || r=1; wait $B || r=1; [ $r = 0 ] || exit 1
lipo -create -output "$ROOT/vendor/out/minidlnad" "$ROOT"/vendor/work/{arm64,x86_64}/minidlna/minidlnad
strip "$ROOT/vendor/out/minidlnad"
# Лицензии лежат рядом с сервером: в Actions кешируется только vendor/out.
mkdir -p "$ROOT/vendor/out/licenses"
for f in minidlna/COPYING ffmpeg/COPYING.LGPLv2.1 jpeg/LICENSE.md exif/COPYING id3tag/COPYING ogg/COPYING vorbis/COPYING flac/COPYING.Xiph; do
  cp "$ROOT/vendor/work/arm64/$f" "$ROOT/vendor/out/licenses/${f%%/*}.txt"
done
# Наружу — только системное, иначе на чужом Mac не запустится.
if otool -L "$ROOT/vendor/out/minidlnad" | grep -E '^\s' | grep -vE '^\s+(/usr/lib/|/System/)'; then echo "Есть несистемные зависимости"; exit 1; fi
ls -lh "$ROOT/vendor/out/minidlnad"
