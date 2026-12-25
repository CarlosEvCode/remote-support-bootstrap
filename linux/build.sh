#!/usr/bin/env bash
# Genera dist/remote-support-linux-x86_64.tar.gz y fija su SHA-256 en install.sh.
# Requiere podman (o docker con BuildKit). Despues hay que subir el tar al Release.
set -euo pipefail
cd "$(dirname "$0")"

CLOUDFLARED_VERSION=2026.12.2
CLOUDFLARED_SHA256=758796d8fdea3c095a6899865e50a7a80b99d12d63a6e0e881ac14dcb1da51c2
ASSET=remote-support-linux-x86_64.tar.gz

engine=$(command -v podman || command -v docker) || { echo 'Falta podman o docker' >&2; exit 1; }
dist=$PWD/dist
mkdir -p "$dist"
work=$(mktemp -d "$dist/work.XXXXXX")
trap 'rm -rf "$work"' EXIT

"$engine" build --platform linux/amd64 --output "type=local,dest=$work/root" -f bundle/Containerfile bundle

cf=$dist/cloudflared-$CLOUDFLARED_VERSION
echo "$CLOUDFLARED_SHA256  $cf" | sha256sum -c --status 2>/dev/null || curl -fL -o "$cf" \
  "https://github.com/cloudflare/cloudflared/releases/download/$CLOUDFLARED_VERSION/cloudflared-linux-amd64"
echo "$CLOUDFLARED_SHA256  $cf" | sha256sum -c -

chmod 755 "$work/root"
install -m755 "$cf" "$work/root/cloudflared"
install -m755 remote-support "$work/root/remote-support"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime='2026-01-01 00:00Z' \
  -C "$work/root" -cf - . | gzip -n9 >"$dist/$ASSET"

sha=$(sha256sum "$dist/$ASSET" | cut -d' ' -f1)
sed -i "s/^SHA256=.*/SHA256=$sha/" install.sh
echo "Listo: $dist/$ASSET"
echo "SHA-256 $sha (ya fijado en install.sh)"
