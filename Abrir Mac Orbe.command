#!/bin/bash
# Abre o Mac Orbe instalado. Se ainda não estiver instalado, compila e instala antes.
cd "$(dirname "$0")"
for APP in "$HOME/Applications/Mac Orbe.app" "$HOME/Applications/Mac Orbe (2).app"; do
  if [ -d "$APP" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist" 2>/dev/null)" = "local.felipe.notch" ]; then
    open "$APP"; exit 0
  fi
done
Scripts/build.sh --install --open
