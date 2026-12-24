#!/usr/bin/env bash
# prancha.sh — monta uma prancha (contact sheet) para revisão.
#   ./prancha.sh pasta-de-pngs saida.jpg [colunas]            quadros soltos de render.mjs --stills
#   ./prancha.sh video.mp4 saida.jpg [colunas] [quadros/s]      amostra um vídeo (padrão 4 q/s)
set -euo pipefail
src="$1"; out="$2"; cols="${3:-6}"; rate="${4:-4}"
if [ -d "$src" ]; then
  n=$(ls "$src"/*.png | wc -l); rows=$(( (n + cols - 1) / cols ))
  ffmpeg -y -loglevel error -pattern_type glob -i "$src/*.png" -vf "scale=480:-2,drawtext=text='%{n}':x=8:y=8:fontcolor=white:box=1:boxcolor=black@0.5:fontsize=18,tile=${cols}x${rows}:padding=6:color=0x202020" -frames:v 1 -q:v 3 "$out" 2>/dev/null \
  || ffmpeg -y -loglevel error -pattern_type glob -i "$src/*.png" -vf "scale=480:-2,tile=${cols}x${rows}:padding=6:color=0x202020" -frames:v 1 -q:v 3 "$out"
else
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$src"); n=$(python3 -c "import math;print(math.ceil($dur*$rate))"); rows=$(( (n + cols - 1) / cols ))
  ffmpeg -y -loglevel error -i "$src" -vf "fps=${rate},scale=360:-2,drawtext=text='%{pts\:hms}':x=6:y=6:fontcolor=white:box=1:boxcolor=black@0.5:fontsize=16,tile=${cols}x${rows}:padding=4:color=0x202020" -frames:v 1 -q:v 3 "$out" 2>/dev/null \
  || ffmpeg -y -loglevel error -i "$src" -vf "fps=${rate},scale=360:-2,tile=${cols}x${rows}:padding=4:color=0x202020" -frames:v 1 -q:v 3 "$out"
fi
echo "prancha: $out"
