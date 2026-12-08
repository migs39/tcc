#!/bin/bash
# Gera o pacote .deb do programa local para Linux (Debian/Ubuntu), o par do
# LivrariaOT-cliente.zip do build_app.bat. Leva a linha de comando `livraria`
# e o `ot-helper`; a janela gráfica só existe no Windows (D-014).
#
# Pré-requisitos: Go (versão do programa-local/go.mod), cmake, g++, dpkg-deb
# e o libOTe compilado por scripts/build_libote.sh.
#
# Variáveis (todas opcionais):
#   PUBLICO=https://<maquina>.<tailnet>.ts.net  embute o site (443) e a CDN
#                                               (8443) públicos, como no Windows
#   CHAVE=<hex>        chave pública do catálogo; sem ela, usa a de
#                      site/chave_pacote.ed25519 (go run ./cmd/chave-pacote)
#   VERSAO=1.0         versão do pacote
#   SEM_TESTES=1       não roda os testes de protocolo/ e programa-local/
#
# Saída: bin/livraria-ot_<versao>_<arq>.deb e o SHA-256 na tela.
#
# Uso: PUBLICO=https://... bash scripts/build_deb.sh
set -eu
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
BIN=$RAIZ/bin
VERSAO=${VERSAO:-1.0}
ARQ=$(dpkg --print-architecture)
NOME=livraria-ot
PKG=$BIN/deb/${NOME}_${VERSAO}_$ARQ
DEB=$BIN/${NOME}_${VERSAO}_$ARQ.deb
DEPS=$RAIZ/ot-helper/deps
mkdir -p "$BIN"

echo "=== chave do catálogo"
if [ -z "${CHAVE:-}" ]; then
  CHAVE=$(cd "$RAIZ/site" && go run ./cmd/chave-pacote)
fi
[[ $CHAVE =~ ^[0-9a-f]{64}$ ]] || { echo "ERRO: chave inválida: '$CHAVE'" >&2; exit 1; }
echo "chave pública: $CHAVE"
# -s -w: sem tabela de símbolos e depuração; -trimpath: sem caminhos desta máquina.
FLAGS="-s -w -X main.chavePacote=$CHAVE"
if [ -n "${PUBLICO:-}" ]; then
  PUBLICO=${PUBLICO%/}
  FLAGS="$FLAGS -X main.siteURL=$PUBLICO -X main.cdnURL=$PUBLICO:8443"
  echo "endereços embutidos: site $PUBLICO  cdn $PUBLICO:8443"
fi

echo "=== ot-helper"
[ -d "$DEPS/install/lib/cmake/libOTe" ] || { echo "ERRO: libOTe ausente; rode scripts/build_libote.sh" >&2; exit 1; }
# libstdc++ e libgcc estáticos: o pacote só depende da libc, como o zip do
# Windows leva o runtime do VC++ ao lado do ot-helper.
cmake -S "$RAIZ/ot-helper" -B "$RAIZ/ot-helper/build-linux" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$DEPS/install" \
  -DCMAKE_EXE_LINKER_FLAGS="-static-libstdc++ -static-libgcc"
cmake --build "$RAIZ/ot-helper/build-linux" --parallel "$(nproc)"

echo "=== livraria"
mkdir -p "$BIN/linux"
(cd "$RAIZ/programa-local" && CGO_ENABLED=0 go build -trimpath -ldflags "$FLAGS" -o "$BIN/linux/livraria" ./cmd/livraria)
install -m 755 -s "$RAIZ/ot-helper/build-linux/ot-helper" "$BIN/linux/ot-helper"

if [ -z "${SEM_TESTES:-}" ]; then
  echo "=== testes"
  for M in protocolo programa-local; do
    (cd "$RAIZ/$M" && OT_HELPER=$BIN/linux/ot-helper go test -count=1 ./...)
  done
fi

echo "=== pacote"
rm -rf "$PKG"
# O ot-helper fica ao lado do executável real; /usr/bin/livraria é um link e
# os.Executable resolve o link, então o programa acha o ot-helper sem PATH.
install -d "$PKG/DEBIAN" "$PKG/usr/bin" "$PKG/usr/lib/$NOME" "$PKG/usr/share/doc/$NOME"
install -m 755 "$BIN/linux/livraria" "$BIN/linux/ot-helper" "$PKG/usr/lib/$NOME/"
ln -s "../lib/$NOME/livraria" "$PKG/usr/bin/livraria"
install -m 644 "$RAIZ/scripts/LEIA-ME-cliente-linux.txt" "$PKG/usr/share/doc/$NOME/LEIA-ME"
{
  echo "Livraria OT - programa local (TCC, Poli-USP 2026)"
  echo "Código-fonte: https://github.com/migs39/tcc"
  echo
  echo "O ot-helper inclui o libOTe e o libsodium (estáticos), com as licenças abaixo."
  for L in "$DEPS/libOTe/LICENSE" "$DEPS/libOTe/out/libsodium/LICENSE"; do
    [ -f "$L" ] && { echo; echo "--- ${L#$DEPS/}"; cat "$L"; }
  done
} > "$PKG/usr/share/doc/$NOME/copyright"
chmod 644 "$PKG/usr/share/doc/$NOME/copyright"

# Dependências do ot-helper calculadas pelo dpkg-shlibdeps (na prática, a libc).
DEP=libc6
if command -v dpkg-shlibdeps > /dev/null; then
  T=$(mktemp -d)
  mkdir "$T/debian"
  printf 'Source: %s\n\nPackage: %s\nArchitecture: any\n' "$NOME" "$NOME" > "$T/debian/control"
  D=$(cd "$T" && dpkg-shlibdeps -O "$PKG/usr/lib/$NOME/ot-helper" 2> /dev/null | sed -n 's/^shlibs:Depends=//p')
  rm -rf "$T"
  [ -n "$D" ] && DEP=$D
fi

cat > "$PKG/DEBIAN/control" <<FIM
Package: $NOME
Version: $VERSAO
Architecture: $ARQ
Maintainer: ${MANTENEDOR:-Livraria OT <https://github.com/migs39/tcc>}
Installed-Size: $(du -sk "$PKG/usr" | cut -f1)
Depends: $DEP
Section: net
Priority: optional
Homepage: https://github.com/migs39/tcc
Description: Livraria OT - programa local (linha de comando)
 Cliente da Livraria OT, protótipo do TCC (Poli-USP 2026): a loja recebe o
 pagamento, mas não sabe quais livros você comprou, porque a escolha é
 protegida por Oblivious Transfer (libOTe, MR19).
 .
 Comando: livraria (sem argumentos, lista os comandos). Os dados ficam em ~/.config/livraria-ot.
FIM

chmod -R u=rwX,go=rX "$PKG"
chmod 755 "$PKG/usr/lib/$NOME/livraria" "$PKG/usr/lib/$NOME/ot-helper"
dpkg-deb --root-owner-group -Zxz --build "$PKG" "$DEB"
dpkg-deb --info "$DEB"
sha256sum "$DEB"
