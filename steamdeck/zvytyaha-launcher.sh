#!/bin/bash
# Лаунчер «Звитяги» для Steam Deck / Linux.
# Steam запускає саме цей файл — він ніколи не змінюється, тож гру не треба додавати в Steam повторно.
# Лаунчер перевіряє нову версію на GitHub, за потреби завантажує її й запускає гру.
DIR="$HOME/Games/Zvytyaha"
GAME="$DIR/Zvytyaha-Godot.x86_64"
REL="https://github.com/Geres/zvytyaha-releases/releases/download/godot"
mkdir -p "$DIR"
cd "$DIR" || exit 1

note() { command -v zenity >/dev/null && zenity --info --no-wrap --title="Звитяга" --text="$1" --timeout=4 2>/dev/null; }

remote=$(curl -fsSL --max-time 10 "$REL/version.json?t=$(date +%s)" 2>/dev/null)
rbuild=$(printf '%s' "$remote" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("build",0))' 2>/dev/null || echo 0)
lbuild=$(cat "$DIR/build.txt" 2>/dev/null || echo 0)

if [ ! -x "$GAME" ] || { [ "$rbuild" -gt 0 ] 2>/dev/null && [ "$rbuild" -gt "$lbuild" ] 2>/dev/null; }; then
  tmp="$GAME.download"
  if command -v zenity >/dev/null; then
    ( curl -fL --progress-bar "$REL/Zvytyaha-Godot.x86_64" -o "$tmp" 2>&1 | stdbuf -oR -eR tr '\r' '\n' | grep --line-buffered -oE '[0-9]+\.[0-9]' | sed -u 's/\..*//' ) \
      | zenity --progress --auto-close --no-cancel --title="Звитяга" --text="Завантажую версію $rbuild…" 2>/dev/null
  else
    curl -fL "$REL/Zvytyaha-Godot.x86_64" -o "$tmp"
  fi
  if [ -s "$tmp" ] && [ "$(stat -c%s "$tmp")" -gt 10000000 ]; then
    chmod +x "$tmp" && mv -f "$tmp" "$GAME" && echo "$rbuild" > "$DIR/build.txt"
  else
    rm -f "$tmp"
    [ -x "$GAME" ] || { note "Не вдалося завантажити гру. Перевірте інтернет і спробуйте ще раз."; exit 1; }
  fi
fi

# вбудоване оновлення в грі вимикаємо — цим займається лаунчер
export ZV_EXTERNAL_LAUNCHER=1
exec "$GAME" "$@"
