#!/bin/bash
# Импорт новых файлов, по одному за раз. Нужен после новых картинок, моделей, сцен
S=$(cd "$(dirname "$0")" && pwd)
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
for i in $(seq 90); do mkdir "$S/import.lock" 2>/dev/null && break; sleep 1; done
trap 'rmdir "$S/import.lock"' EXIT
cd /c/GodotProjects/zeldaclone; timeout 100 "$G" --headless --path . --import > "$S/import.log" 2>&1
grep -A2 'SCRIPT ERROR\|Parse Error\|ERROR' "$S/import.log" | grep -v minimal_theme | head -20; echo import done
