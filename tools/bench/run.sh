#!/usr/bin/env bash
# Проверки мода без игры. Нужны JDK 17+ и, для картинок, Python с numpy и Pillow.
#   ./run.sh            все проверки, в конце число «ok» и список «FAIL»
#   ./run.sh er p3      только эти
#   MOD=путь/к/42/media/lua/client ./run.sh er     другая версия мода, чтобы сравнить
# Рядом должны лежать java/ (исходники Lua-машины и заглушки классов игры) и stdlib.lua (из папки игры).
# В публичном репозитории их нет, они есть в архиве, который получил пользователь.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
MOD="${MOD:-../../42/media/lua/client}"
[[ -d java && -f stdlib.lua ]] || { echo "Нет java/ или stdlib.lua, см. начало run.sh" >&2; exit 1; }
mkdir -p shots results
if [[ ! -f out/Host.class ]]; then
  mkdir -p out
  javac -nowarn -d out $(find java -name '*.java') Host.java
fi
ALL=(er er2 w1 o1 k1 k2 a1 q1 pile d2 rain2 oldr v1 b1 p3 wl g2 v10 sv ms fs tr tw tx tm rm pz wn wm rn va wq dr bl cv rg gr pm fu)
tests=("$@"); (( $# )) || tests=("${ALL[@]}")
i=0
for t in "${tests[@]}"; do
  timeout 110 java -cp out Host "$MOD" mock.lua "$t.lua" > "results/$t.txt" 2>&1 &
  if (( ++i % 4 == 0 )); then wait || true; fi
done
wait || true
cd results
if (( $# )); then for t in "${tests[@]}"; do echo "== $t"; grep -v '^Picked up' "$t.txt" | grep -v '^\s*at ' | head -40; done; fi
echo "ok: $(cat $(printf '%s.txt ' "${tests[@]}") | grep -c '^ok' || true)"
grep -H '^FAIL\|LUA ERROR' $(printf '%s.txt ' "${tests[@]}") || echo "ошибок нет"
