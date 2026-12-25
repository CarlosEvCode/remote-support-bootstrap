#!/usr/bin/env bash
# Instala el soporte remoto para Linux y lo abre.
#   curl -fsSL https://raw.githubusercontent.com/CarlosEvCode/remote-support-bootstrap/main/linux/install.sh | bash
# Los argumentos se pasan a remote-support:  ... | bash -s -- lan
set -euo pipefail

VERSION=linux-v1
ASSET=remote-support-linux-x86_64.tar.gz
SHA256=892364c1542f3a94f921a80f336b4a96ce261a5fd426e2954caa849309bec8c8
URL=${REMOTE_SUPPORT_URL:-https://github.com/CarlosEvCode/remote-support-bootstrap/releases/download/$VERSION/$ASSET}

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

main() {
  ((EUID != 0)) || die 'Ejecutalo con tu usuario normal; pedira sudo cuando haga falta.'
  [[ $(uname -sm) == 'Linux x86_64' ]] || die "Solo hay binarios para Linux x86_64 (este es $(uname -sm))."
  local cmd
  for cmd in curl tar gzip sha256sum sudo ip ss awk; do
    command -v "$cmd" >/dev/null || die "Falta el comando '$cmd'."
  done

  if [[ $(cat /opt/remote-support/SHA256 2>/dev/null) != "$SHA256" ]]; then
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    echo '==> Descargando los binarios'
    curl -fL --progress-bar --retry 3 -o "$tmp/$ASSET" "$URL" || die "No se pudo descargar $URL"
    echo "$SHA256  $tmp/$ASSET" | sha256sum -c --status || die 'El SHA-256 no coincide; no se instala nada.'
    echo '==> Instalando en /opt/remote-support (se pedira tu clave de sudo)'
    # Root vuelve a comprobar su propia copia: /tmp la controla el usuario.
    # shellcheck disable=SC2016
    sudo bash -c 'set -euo pipefail; umask 022
      new=$(mktemp -d /opt/.remote-support.XXXXXX); trap "rm -rf \"$new\"" EXIT
      cp "$1" "$new/a.tgz"; echo "$2  $new/a.tgz" | sha256sum -c --status
      mkdir "$new/root"; tar -xzf "$new/a.tgz" -C "$new/root" --no-same-owner
      chmod 755 "$new/root"; echo "$2" > "$new/root/SHA256"
      rm -rf /opt/remote-support; mv "$new/root" /opt/remote-support
      mkdir -p /usr/local/bin; ln -sfn /opt/remote-support/remote-support /usr/local/bin/remote-support' \
      _ "$tmp/$ASSET" "$SHA256" || die 'No se pudo instalar.'
    rm -rf "$tmp"; trap - EXIT
  fi
  echo '==> Instalado. La proxima vez basta con ejecutar: remote-support'
  exec /opt/remote-support/remote-support "$@"
}

main "$@"
