#!/usr/bin/env bash
set -Eeuo pipefail
if [[ $# != 2 ]]; then echo "Usage: $0 DEPLOY_DIRECTORY CONFERENCE_ID" >&2; exit 2; fi
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
deploy=$(realpath -e -- "$1")
conf=$2
[[ "$conf" =~ ^[a-zA-Z0-9_-]+$ ]] || { echo 'Invalid conference ID' >&2; exit 2; }
target="$deploy/conferences/$conf"
[[ -d "$target/actdocs/templates" && -d "$target/wwwdocs" ]] || { echo 'Conference not found' >&2; exit 1; }
docker compose --project-directory "$deploy" config --quiet
umask 077
mkdir -p "$deploy/backups"
backup=$(mktemp "$deploy/backups/theme-XXXXXXXX.tar.gz")
tar -C "$deploy" -czf "$backup" "conferences/$conf"
if [[ -f "$deploy/.pcc-proposals-enabled" ]]; then
  perl "$repo/scripts/setup-proposals.pl" "$deploy" --conference "$conf" --activate
fi
mkdir -p "$target/actdocs/templates/menus"
cp "$repo/theme/actdocs/templates/menu" "$target/actdocs/templates/menu"
cp "$repo"/theme/actdocs/templates/menus/* "$target/actdocs/templates/menus/"
chmod 644 "$target/actdocs/templates/menu" "$target"/actdocs/templates/menus/*
cp "$repo/theme/actdocs/templates/ui" "$target/actdocs/templates/ui"
cp "$repo/theme/actdocs/templates/login" "$target/actdocs/templates/login"
chmod 644 "$target/actdocs/templates/login"

mkdir -p "$target/actdocs/templates/news"
cp "$repo/theme/actdocs/templates/news/list" "$target/actdocs/templates/news/list"
chmod 644 "$target/actdocs/templates/news/list"

mkdir -p "$target/actdocs/templates/talk"
for template in talk_list added notify_accept_body; do
  install -m 644 "$repo/theme/actdocs/templates/talk/$template" "$target/actdocs/templates/talk/$template"
done

mkdir -p "$target/actdocs/templates/user" "$target/actdocs/templates/core/user"
cp -R "$repo"/theme/actdocs/templates/user/. "$target/actdocs/templates/user/"
cp "$repo"/theme/actdocs/templates/core/user/* "$target/actdocs/templates/core/user/"
chmod 755 "$target/actdocs/templates/core" "$target/actdocs/templates/core/user"
find "$target/actdocs/templates/user" -type d -exec chmod 755 {} +
find "$target/actdocs/templates/user" "$target/actdocs/templates/core/user" -type f -exec chmod 644 {} +
# Only the general conference owns the donation page. Older edition URLs
# redirect there through the managed home proxy configuration.
for page in "$repo"/theme/actdocs/static/*.html; do
  [[ "$conf" != conference && "${page##*/}" == donate.html ]] && continue
  cp "$page" "$target/actdocs/static/"
done
for page in "$repo/editions/$conf/"*.html; do
  [[ -f "$page" ]] || continue
  [[ "$conf" != conference && "${page##*/}" == donate.html ]] && continue
  cp "$page" "$target/actdocs/static/"
done

if [[ "$conf" == conference ]]; then
  # Act checks local static before templates. Edition creation copies only
  # source templates, so new editions use Act's full conference account page.
  install -d -m 755 "$target/actdocs/static/user"
  install -m 644 "$repo/editions/conference/user/main" "$target/actdocs/static/user/main"
else
  rm -f -- "$target/actdocs/static/donate.html" "$target/actdocs/static/speaker-faq.html"
fi

chmod 644 "$target"/actdocs/static/*.html
mkdir -p "$target/wwwdocs/css"
cp "$repo/theme/wwwdocs/css/style.css" "$target/wwwdocs/css/style.css"
chmod 644 "$target/actdocs/templates/ui" "$target/actdocs/static/index.html" "$target/wwwdocs/css/style.css"
mkdir -p "$target/wwwdocs/images"
chmod 755 "$target/wwwdocs/images"
cp "$repo"/theme/wwwdocs/images/*.jpg "$repo"/theme/wwwdocs/images/*.webp "$repo"/theme/wwwdocs/images/*.png "$target/wwwdocs/images/"
chmod 644 "$target"/wwwdocs/images/*.jpg "$target"/wwwdocs/images/*.webp "$target"/wwwdocs/images/*.png
mkdir -p "$target/wwwdocs/fonts"
chmod 755 "$target/wwwdocs/fonts"
cp "$repo"/theme/wwwdocs/fonts/*.woff2 "$repo/theme/wwwdocs/fonts/OFL.txt" "$target/wwwdocs/fonts/"
chmod 644 "$target/wwwdocs/fonts/OFL.txt"
chmod 644 "$target"/wwwdocs/fonts/*.woff2
docker compose --project-directory "$deploy" restart act
printf 'Theme installed. Backup: %s\n' "$backup"
printf 'Rollback: %s/scripts/restore-theme.sh %q %q\n' "$repo" "$deploy" "$backup"
