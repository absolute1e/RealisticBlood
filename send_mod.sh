#!/usr/bin/env bash
# Пакует мод в zip и отправляет его в группу Telegram.
#
#   ./send_mod.sh "Первое изменение" "Второе изменение"   отправить со своим списком
#   ./send_mod.sh                                         список из коммитов с прошлой версии
#   ./send_mod.sh --dry-run [...]                         собрать и показать, но не отправлять
#
# Токен бота берётся только из переменной окружения TG_BOT_TOKEN.
set -euo pipefail
export LC_ALL=C.UTF-8

CHAT_ID="-1002579388181"   # группа для отправки мода
MOD_NAME="RealisticBlood"
MOD_DIRS=(42 common)
MAX_BYTES=$((50 * 1024 * 1024))   # предел Bot API для sendDocument
MAX_LIST=850                      # подпись к файлу ограничена 1024 символами

die() { echo "Ошибка: $*" >&2; exit 1; }

dry_run=0
if [[ "${1:-}" == "--dry-run" ]]; then dry_run=1; shift; fi
[[ "${1:-}" != -* ]] || die "неизвестный параметр: $1"

cd "$(dirname "${BASH_SOURCE[0]}")"
command -v zip >/dev/null || die "не установлен zip"
command -v jq >/dev/null || die "не установлен jq"
if (( ! dry_run )) && [[ -z "${TG_BOT_TOKEN:-}" ]]; then
  die "переменная TG_BOT_TOKEN не задана"
fi

version="$(sed -n 's/^modversion=//p' 42/mod.info | tr -d '\r' | head -n1)"
[[ "$version" =~ ^[0-9A-Za-z._-]+$ ]] || die "не удалось прочитать modversion из 42/mod.info"

# Список изменений: из аргументов либо из коммитов после прошлой смены версии.
if (( $# )); then
  changes="$(printf '• %s\n' "$@")"
else
  mapfile -t bumps < <(git log -G'^modversion=' --format=%H -- 42/mod.info)
  if (( ${#bumps[@]} > 1 )); then range="${bumps[1]}..HEAD"; else range="HEAD"; fi
  changes="$(git log --no-merges -n 10 --format='• %s' "$range" -- "${MOD_DIRS[@]}")"
fi
if (( ${#changes} > MAX_LIST )); then changes="${changes:0:MAX_LIST}…"; fi

# Своё сообщение к версии, если есть release_notes/<версия>.txt, идёт в начале.
caption="Realistic Blood $version"
note="release_notes/$version.txt"
if [[ -s "$note" ]]; then caption="$(tr -d '\r' < "$note")"$'\n\n'"$caption"; fi
# Если в нём уже есть «Изменения:», список из коммитов не нужен.
if [[ -n "$changes" ]] && ! { [[ -s "$note" ]] && grep -q '^Изменения:' "$note" && (( ! $# )); }; then caption+=$'\n\nИзменения:\n'"$changes"; fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
archive="${MOD_NAME}_${version}_$(date +%Y-%m-%d).zip"

mkdir "$work/$MOD_NAME"
cp -R "${MOD_DIRS[@]}" "$work/$MOD_NAME/"
(cd "$work" && zip -qr "$archive" "$MOD_NAME" -x '*/.DS_Store' '*/Thumbs.db' '*/desktop.ini')

size="$(wc -c < "$work/$archive")"
(( size <= MAX_BYTES )) || die "архив больше 50 МБ, Telegram его не примет"

echo "Архив: $archive ($((size / 1024)) КБ)"
echo "$caption"

if (( dry_run )); then
  echo "--- проверка: ничего не отправлено"
  unzip -l "$work/$archive" 2>/dev/null | tail -n +4 || true
  exit 0
fi

# Адрес с токеном идёт через stdin, чтобы токена не было в списке процессов.
# Повторов нет намеренно: после обрыва связи файл мог уже дойти.
if ! response="$(printf 'url = "https://api.telegram.org/bot%s/sendDocument"\n' "$TG_BOT_TOKEN" |
  curl -sS -m 180 -K - \
    --form-string "chat_id=$CHAT_ID" \
    --form-string "caption=$caption" \
    -F "document=@$work/$archive;type=application/zip" 2>&1)"; then
  die "нет ответа от Telegram: ${response//"$TG_BOT_TOKEN"/***}"
fi

if [[ "$(jq -r '.ok' <<<"$response" 2>/dev/null)" != "true" ]]; then
  reason="$(jq -r '.description // empty' <<<"$response" 2>/dev/null || true)"
  die "Telegram отказал: ${reason:-непонятный ответ}"
fi
echo "Отправлено, сообщение № $(jq -r '.result.message_id' <<<"$response")"
