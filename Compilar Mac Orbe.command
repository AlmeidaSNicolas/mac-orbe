#!/bin/bash
# Compila o Mac Orbe sem instalar. O resultado fica em build/Release/Mac Orbe.app.
cd "$(dirname "$0")" && Scripts/build.sh
echo; echo "Pronto. Pode fechar esta janela."
