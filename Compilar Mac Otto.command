#!/bin/bash
# Compila o Mac Otto sem instalar. O resultado fica em build/Release/Mac Otto.app.
cd "$(dirname "$0")" && Scripts/build.sh
echo; echo "Pronto. Pode fechar esta janela."
