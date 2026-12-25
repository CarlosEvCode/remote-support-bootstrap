#!/usr/bin/env bash
# Se ejecuta dentro del contenedor: junta binarios, librerias y cargador.
set -euo pipefail
build=$1 out=$2
root=$out/vnc
mkdir -p "$root"/{libexec,lib,bin,share}

for name in w0vncserver x0vncserver vncpasswd; do
  bin=$(find "$build" -type f -name "$name" -perm -u+x | head -1)
  [[ -n $bin ]] || { echo "No se compilo $name" >&2; exit 1; }
  install -s -m755 "$bin" "$root/libexec/$name"
done

# PipeWire carga estos complementos con dlopen; ldd no los descubre.
libdir=/usr/lib/$(uname -m)-linux-gnu
mkdir -p "$root/lib/pipewire-0.3" "$root/lib/spa-0.2"
for m in protocol-native client-node client-device adapter metadata session-manager rt; do
  cp "$libdir/pipewire-0.3/libpipewire-module-$m.so" "$root/lib/pipewire-0.3/"
done
cp -R "$libdir/spa-0.2/support" "$libdir/spa-0.2/videoconvert" "$root/lib/spa-0.2/"
mkdir -p "$root/share/pipewire"
cp /usr/share/pipewire/client.conf "$root/share/pipewire/"
cp -RL /usr/share/X11/xkb "$root/share/xkb"

find "$root/libexec" "$root/lib" -type f -print0 | xargs -0 -n1 ldd 2>/dev/null \
  | awk '$2=="=>" && $3 ~ /^\// {print $3}' | sort -u \
  | while read -r lib; do cp -Ln "$lib" "$root/lib/"; done
loader=$(patchelf --print-interpreter "$root/libexec/vncpasswd")
cp -L "$loader" "$root/lib/ld.so"

for name in w0vncserver x0vncserver vncpasswd; do
  cat > "$root/bin/$name" <<EOS
#!/bin/sh
root=\$(dirname "\$(dirname "\$(readlink -f "\$0")")")
export PIPEWIRE_MODULE_DIR="\$root/lib/pipewire-0.3" SPA_PLUGIN_DIR="\$root/lib/spa-0.2"
export PIPEWIRE_CONFIG_DIR="\$root/share/pipewire"
[ -d /usr/share/X11/xkb ] || export XKB_CONFIG_ROOT="\$root/share/xkb"
# No heredar rutas ni modulos GIO compilados contra otra glibc.
export GIO_MODULE_DIR=/nonexistent
unset LD_LIBRARY_PATH LD_PRELOAD
exec "\$root/lib/ld.so" --library-path "\$root/lib" "\$root/libexec/$name" "\$@"
EOS
  chmod 755 "$root/bin/$name"
done
"$root/bin/vncpasswd" -h >/dev/null 2>&1 || true
"$root/bin/w0vncserver" --version 2>&1 | head -2
"$root/bin/x0vncserver" --version 2>&1 | head -2

# Licencias de lo que se redistribuye.
mkdir -p "$root/share/licenses"
cp /tigervnc.patch "$root/share/licenses/"
cp /src/LICENCE.TXT "$root/share/licenses/tigervnc-GPL-2.txt"
cat > "$root/share/licenses/README" <<EOS
TigerVNC 1.16.2 (GPL-2.0-or-later) con tigervnc.patch (incluido aqui).
Codigo fuente: https://github.com/TigerVNC/tigervnc y el directorio linux/bundle
de https://github.com/CarlosEvCode/remote-support-bootstrap
Las bibliotecas de lib/ son paquetes de Debian 13 sin modificar; sus fuentes
estan en https://sources.debian.org y sus licencias en este directorio.
EOS
for lib in "$root"/lib/*.so*; do
  { dpkg -S "*/$(basename "$lib")" 2>/dev/null || true; } | cut -d: -f1
done | sort -u | while read -r pkg; do
  if [[ -f /usr/share/doc/$pkg/copyright ]]; then cp -L "/usr/share/doc/$pkg/copyright" "$root/share/licenses/$pkg.txt"; fi
done
