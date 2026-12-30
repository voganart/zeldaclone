#!/bin/bash
# Первый шаг в новом чате: bash .claude/skills/zelda-game/scripts/setup.sh <временная папка сессии>
# Копирует туда инструменты, чтобы логи и снимки не попадали в проект.
set -e
mkdir -p "$1/play"; cp -r "$(dirname "$0")"/* "$1/"; echo "готово: $1/runp.sh, $1/import.sh, $1/sheet.py, скрипты — $1/play"
