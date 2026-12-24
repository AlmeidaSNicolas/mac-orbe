#!/bin/bash
# Compila, instala em ~/Applications e abre o Mac Otto de novo.
cd "$(dirname "$0")" && Scripts/build.sh --install --open
echo; echo "Pronto. Pode fechar esta janela."
