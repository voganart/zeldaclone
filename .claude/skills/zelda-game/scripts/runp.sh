#!/bin/bash
# runp.sh <скрипт из play/ без .gd> [таймаут, с] [1280x720] — игра без звука, на скрытом рабочем столе
export DISABLE_RTSS_LAYER=1 VK_LOADER_LAYERS_DISABLE='~implicit~'
S=$(cygpath -m "$(cd "$(dirname "$0")" && pwd)")
G="C:/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
cd /c/GodotProjects/zeldaclone
python "$S/hidden.py" ${2:-60} "$S/$1.log" "$G" --path . --disable-vsync --windowed --audio-driver Dummy --max-fps 60 --resolution ${3:-1280x720} -s "$S/play/$1.gd"
