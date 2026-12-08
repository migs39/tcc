#!/bin/bash
# Compila o libOTe (MR19 + libsodium) no Linux, como o build_libote.bat faz no
# Windows. Instala em ot-helper/deps/install; a saída vai para build_libote.log.
#
# Pré-requisitos (Debian/Ubuntu):
#   sudo apt install build-essential cmake git python3 autoconf automake libtool
# (autoconf/automake/libtool: o libOTe gera o libsodium do fork osu-crypto
# com o autogen.sh.)
#
# Conjunto de instruções fixo (SSE, AVX e AVX2 ligados; AVX-512 desligado), e
# não o detectado nesta CPU: o ot-helper roda em qualquer x86-64 com AVX2
# (Intel desde 2013, AMD desde 2015). Só SSE não compila no GCC: com SSE, o
# CuckooIndex.h do libOTe liga as rotinas AVX2 do libdivide.
set -eu
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
DEPS=$RAIZ/ot-helper/deps
LOG=$RAIZ/scripts/build_libote.log
mkdir -p "$DEPS"
{
  echo "=== inicio $(date)"
  cd "$DEPS"
  [ -d libOTe ] || git clone --depth 1 https://github.com/osu-crypto/libOTe.git
  cd libOTe
  git log -1 --format=%H
  python3 build.py --sodium \
    -D ENABLE_MR=ON -D ENABLE_IKNP=OFF -D ENABLE_SILENTOT=OFF \
    -D ENABLE_SOFTSPOKEN_OT=OFF -D ENABLE_KOS=OFF -D ENABLE_DELTA_KOS=OFF \
    -D ENABLE_SSE=ON -D ENABLE_AVX=ON -D ENABLE_AVX2=ON -D ENABLE_AVX512=OFF \
    --par="$(nproc)" --install="$DEPS/install"
  if [ -d "$DEPS/install/lib/cmake/libOTe" ]; then echo "=== INSTALADO"; else echo "=== NAO INSTALADO"; exit 1; fi
  echo "=== fim $(date)"
} > "$LOG" 2>&1
