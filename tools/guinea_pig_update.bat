@echo off
rem Guinea pig: GuineaPig.blend -> glb -> Godot scene. Save the .blend and close the Godot editor first.
setlocal
cd /d "%~dp0.."
set "BLENDER=C:\Program Files (x86)\Steam\steamapps\common\Blender\blender.exe"
set "GODOT=C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
tasklist /fi "imagename eq godot.windows.opt.tools.64.exe" | "%SystemRoot%\System32\find.exe" /i "godot" >nul && (echo Close the Godot editor first. & goto end)
"%BLENDER%" -b --factory-startup tools\blender\GuineaPig.blend -P tools\blender\export_guinea_pig.py | "%SystemRoot%\System32\findstr.exe" "PIG Error"
"%GODOT%" --headless --path . --import >nul 2>&1
"%GODOT%" --headless --path . -s tools/bake_guinea_pig.gd 2>&1 | "%SystemRoot%\System32\findstr.exe" "PIG"
:end
if not "%1"=="nopause" pause
