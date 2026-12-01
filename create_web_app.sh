#!/usr/bin/env bash
#
# Cria um lançador .desktop para abrir um site como aplicativo do Chrome/Chromium.

set -euo pipefail

readonly VERSION="0.2.0"
readonly PROGRAM_NAME="${0##*/}"
readonly DATA_HOME="${XDG_DATA_HOME:-"$HOME/.local/share"}"
readonly APPLICATIONS_DIR="$DATA_HOME/applications"
readonly ICONS_DIR="$DATA_HOME/icons/webapps"
readonly INSTALLER_MARKER="#fabrix-code/create-webapp"
readonly WEBAPP_EXEC_REGEX='^Exec=.*(chrome|chromium).*[[:space:]]+--app(=|[[:space:]]).+'

URL=""
TITLE=""
DESCRIPTION=""
ICON=""
INTERACTIVE=false
BROWSER_ARGS=()

usage() {
  cat <<EOF
Usage: $PROGRAM_NAME [list|--url=URL] [--title=NAME] [--desc=DESCRIPTION] [--icon=URL|PATH] [--help] [--version]

Creates a Google Chrome or Chromium web app launcher in the system menu.

Options:
  --url=URL             http(s) URL to open. If omitted, starts interactive mode.
  --title=NAME          Name shown in the menu. Defaults to the domain name.
  --desc=DESCRIPTION    Description shown by the system. Defaults to the domain.
  --icon=URL|PATH       http(s) URL or path to an icon file.
  --help                Show this help.
  --version             Show the program version.
  list                  List installed Chrome/Chromium web apps.
  remove [ID]           Remove a web app from the list; asks for the ID if omitted.

Examples:
  $PROGRAM_NAME --url=https://mail.google.com --title=Gmail
  $PROGRAM_NAME list
  $PROGRAM_NAME remove 2
  $PROGRAM_NAME
EOF
}

WEBAPP_FILES=()
WEBAPP_NAMES=()

collect_web_apps() {
  local desktop_file app_name
  local -a desktop_files=()

  WEBAPP_FILES=()
  WEBAPP_NAMES=()

  shopt -s nullglob
  desktop_files=("$APPLICATIONS_DIR"/*.desktop)
  shopt -u nullglob

  for desktop_file in "${desktop_files[@]}"; do
    grep -Eiq "$WEBAPP_EXEC_REGEX" "$desktop_file" || continue

    app_name=$(sed -n '/^Name=/{s/^Name=//;p;q;}' "$desktop_file")
    app_name=${app_name:-"${desktop_file##*/}"}
    app_name=${app_name%.desktop}

    WEBAPP_FILES+=("$desktop_file")
    WEBAPP_NAMES+=("$app_name")
  done
}

has_installer_marker() {
  local desktop_file=$1

  [[ "$(tail -c "${#INSTALLER_MARKER}" "$desktop_file")" == "$INSTALLER_MARKER" ]]
}

list_web_apps() {
  local index marker

  collect_web_apps
  for index in "${!WEBAPP_FILES[@]}"; do
    marker=" "
    if has_installer_marker "${WEBAPP_FILES[$index]}"; then
      marker="*"
    fi
    printf '%d)%s %s\n' "$((index + 1))" "$marker" "${WEBAPP_NAMES[$index]}"
  done

  printf '\nApps installed with create-webapp are marked with "*".\n'
}

remove_web_app() {
  local selection=${1:-}
  local desktop_file app_name icon

  collect_web_apps
  if ((${#WEBAPP_FILES[@]} == 0)); then
    die "no Chrome/Chromium web app found."
  fi

  if [[ -z "$selection" ]]; then
    list_web_apps
    read -r -p "ID of the web app to remove: " selection || die "could not read the ID."
  fi

  [[ "$selection" =~ ^[1-9][0-9]*$ ]] || die "provide a valid ID from the list."
  ((selection <= ${#WEBAPP_FILES[@]})) || die "ID not in the list: $selection"

  desktop_file=${WEBAPP_FILES[selection - 1]}
  app_name=${WEBAPP_NAMES[selection - 1]}
  icon=$(sed -n '/^Icon=/{s/^Icon=//;p;q;}' "$desktop_file")

  rm -f "$desktop_file"
  if [[ -n "$icon" && "$icon" == "$ICONS_DIR"/* ]]; then
    rm -f "$icon"
  fi

  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPLICATIONS_DIR" >/dev/null 2>&1 || true
  fi

  printf 'Webapp removed: %s\n' "$app_name"
  printf 'Launcher: %s\n' "$desktop_file"
}

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

find_browser() {
  local candidate flatpak app_id

  for candidate in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$candidate" >/dev/null 2>&1; then
      BROWSER_ARGS=("$(command -v "$candidate")")
      return 0
    fi
  done

  if command -v flatpak >/dev/null 2>&1; then
    flatpak=$(command -v flatpak)
    for app_id in com.google.Chrome org.chromium.Chromium; do
      if "$flatpak" info "$app_id" >/dev/null 2>&1; then
        BROWSER_ARGS=("$flatpak" run "$app_id")
        return 0
      fi
    done
  fi

  return 1
}

validate_url() {
  local value=$1

  [[ "$value" =~ ^https?://[^[:space:]/?#]+([/:?#][^[:space:]]*)?$ ]]
}

url_host() {
  local authority

  authority=${1#*://}
  authority=${authority%%[/?#]*}
  authority=${authority##*@}
  authority=${authority%%:*}
  printf '%s' "$authority"
}

default_title() {
  local value=$1

  if [[ "${value,,}" == www.* ]]; then
    value=${value:4}
  fi
  printf '%s' "${value^}"
}

slugify() {
  local value=$1

  value=$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')
  value=$(printf '%s' "$value" | tr -cs 'a-z0-9' '-')
  value=${value#-}
  value=${value%-}
  printf '%s' "${value:-site}"
}

url_hash() {
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s' "$1" | sha256sum | cut -c1-12
  else
    printf '%s' "$1" | cksum | awk '{print $1}'
  fi
}

escape_desktop_value() {
  local value=$1

  value=${value//\\/\\\\}
  printf '%s' "$value"
}

fetch_url() {
  local source=$1
  local destination=$2

  if command -v curl >/dev/null 2>&1; then
    curl --fail --location --silent --show-error --output "$destination" "$source"
  elif command -v wget >/dev/null 2>&1; then
    wget --quiet --output-document="$destination" "$source"
  else
    return 127
  fi
}

url_origin() {
  local source=$1
  local scheme authority

  scheme=${source%%://*}
  authority=${source#*://}
  authority=${authority%%[/?#]*}
  printf '%s://%s' "$scheme" "$authority"
}

icon_extension_from_url() {
  local source=$1
  local name extension

  name=${source%%\?*}
  name=${name%%\#*}
  extension=${name##*.}
  if [[ "$extension" =~ ^(png|svg|ico|webp|jpe?g|gif)$ ]]; then
    printf '%s' "$(printf '%s' "$extension" | tr '[:upper:]' '[:lower:]')"
  else
    printf '%s' "png"
  fi
}

resolve_url() {
  local page_url=$1
  local reference=$2
  local scheme clean_page path

  case "$reference" in
    http://*|https://*)
      printf '%s' "$reference"
      return
      ;;
    //*)
      scheme=${page_url%%:*}
      printf '%s:%s' "$scheme" "$reference"
      return
      ;;
    /*)
      printf '%s%s' "$(url_origin "$page_url")" "$reference"
      return
      ;;
    \?*)
      clean_page=${page_url%%\#*}
      clean_page=${clean_page%%\?*}
      printf '%s%s' "$clean_page" "$reference"
      return
      ;;
  esac

  clean_page=${page_url%%\#*}
  clean_page=${clean_page%%\?*}
  path=${clean_page#*://}
  if [[ "$path" == */* ]]; then
    printf '%s/%s' "${clean_page%/*}" "$reference"
  else
    printf '%s/%s' "$(url_origin "$page_url")" "$reference"
  fi
}

extract_link_attribute() {
  local tag=$1
  local attribute=$2
  local value

  value=$(printf '%s\n' "$tag" | sed -nE "s/.*[[:space:]]${attribute}[[:space:]]*=[[:space:]]*\"([^\"]*)\".*/\1/Ip")
  if [[ -z "$value" ]]; then
    value=$(printf '%s\n' "$tag" | sed -nE "s/.*[[:space:]]${attribute}[[:space:]]*=[[:space:]]*'([^']*)'.*/\1/Ip")
  fi
  if [[ -z "$value" ]]; then
    value=$(printf '%s\n' "$tag" | sed -nE "s/.*[[:space:]]${attribute}[[:space:]]*=[[:space:]]*([^[:space:]>]+).*/\1/Ip")
  fi
  printf '%s' "$value"
}

favicon_candidates() {
  local page_url=$1
  local html_file tag href rel normalized_rel
  local -a icons=()
  local -a shortcuts=()
  local -a apple_icons=()

  command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || return 0

  html_file=$(mktemp)
  if ! fetch_url "$page_url" "$html_file"; then
    rm -f "$html_file"
    return 0
  fi

  while IFS= read -r tag; do
    href=$(extract_link_attribute "$tag" "href")
    rel=$(extract_link_attribute "$tag" "rel")
    [[ -n "$href" && -n "$rel" && "$href" != data:* ]] || continue

    normalized_rel=${rel,,}
    if [[ "$normalized_rel" == *apple-touch-icon* ]]; then
      apple_icons+=("$(resolve_url "$page_url" "$href")")
    elif [[ "$normalized_rel" == *shortcut* && "$normalized_rel" == *icon* ]]; then
      shortcuts+=("$(resolve_url "$page_url" "$href")")
    elif [[ "$normalized_rel" == *icon* ]]; then
      icons+=("$(resolve_url "$page_url" "$href")")
    fi
  done < <(tr '\n' ' ' <"$html_file" | grep -oiE '<link[[:space:]][^>]*>' || true)

  rm -f "$html_file"
  printf '%s\n' "${icons[@]}" "${shortcuts[@]}" "${apple_icons[@]}" "$(url_origin "$page_url")/favicon.ico"
}

icon_extension_from_file() {
  local icon_file=$1
  local source_url=$2
  local mime_type

  mime_type=$(file --brief --mime-type "$icon_file" 2>/dev/null || true)
  case "$mime_type" in
    image/png) printf '%s' "png" ;;
    image/svg+xml) printf '%s' "svg" ;;
    image/x-icon|image/vnd.microsoft.icon) printf '%s' "ico" ;;
    image/webp) printf '%s' "webp" ;;
    image/jpeg) printf '%s' "jpg" ;;
    image/gif) printf '%s' "gif" ;;
    *)
      if grep -qiE '<svg([[:space:]>])' "$icon_file"; then
        printf '%s' "svg"
      else
        icon_extension_from_url "$source_url"
      fi
      ;;
  esac
}

is_usable_icon() {
  local icon_file=$1
  local source_url=$2
  local mime_type extension

  mime_type=$(file --brief --mime-type "$icon_file" 2>/dev/null || true)
  [[ "$mime_type" != "text/html" && "$mime_type" != "application/xhtml+xml" ]] || return 1
  ! grep -qiE '<(!doctype[[:space:]]+html|html[[:space:]>])' "$icon_file" || return 1
  [[ "$mime_type" == image/* ]] && return 0
  grep -qiE '<svg([[:space:]>])' "$icon_file" && return 0

  extension=$(icon_extension_from_url "$source_url")
  [[ "$extension" == "ico" && "$mime_type" == "application/octet-stream" ]]
}

store_icon() {
  local source_file=$1
  local source_url=$2
  local extension target

  is_usable_icon "$source_file" "$source_url" || return 1
  extension=$(icon_extension_from_file "$source_file" "$source_url")
  target="$ICONS_DIR/$APP_ID.$extension"
  rm -f \
    "$ICONS_DIR/$APP_ID".png \
    "$ICONS_DIR/$APP_ID".svg \
    "$ICONS_DIR/$APP_ID".ico \
    "$ICONS_DIR/$APP_ID".webp \
    "$ICONS_DIR/$APP_ID".jpg \
    "$ICONS_DIR/$APP_ID".jpeg \
    "$ICONS_DIR/$APP_ID".gif

  if [[ "$extension" == "ico" ]] && command -v magick >/dev/null 2>&1; then
    if magick "${source_file}[0]" "$ICONS_DIR/$APP_ID.png" >/dev/null 2>&1; then
      rm -f "$source_file"
      target="$ICONS_DIR/$APP_ID.png"
    else
      mv -f "$source_file" "$target"
    fi
  elif [[ "$extension" == "ico" ]] && command -v convert >/dev/null 2>&1; then
    if convert "${source_file}[0]" "$ICONS_DIR/$APP_ID.png" >/dev/null 2>&1; then
      rm -f "$source_file"
      target="$ICONS_DIR/$APP_ID.png"
    else
      mv -f "$source_file" "$target"
    fi
  else
    mv -f "$source_file" "$target"
  fi

  ICON_TARGET=$target
}

if (($# > 0)) && [[ "$1" == "list" ]]; then
  (($# == 1)) || die "the list subcommand does not take arguments."
  list_web_apps
  exit 0
fi

if (($# > 0)) && [[ "$1" == "remove" ]]; then
  (($# <= 2)) || die "usage: $PROGRAM_NAME remove [ID]"
  if (($# == 2)); then
    remove_web_app "$2"
  else
    remove_web_app
  fi
  exit 0
fi

while (($#)); do
  case $1 in
    --url=*)
      URL=${1#--url=}
      ;;
    --title=*)
      TITLE=${1#--title=}
      ;;
    --desc=*)
      DESCRIPTION=${1#--desc=}
      ;;
    --icon=*)
      ICON=${1#--icon=}
      ;;
    --help)
      usage
      exit 0
      ;;
    --version)
      printf 'create-webapp %s\n' "$VERSION"
      exit 0
      ;;
    *)
      die "unknown option: $1 (use --help to see the options)"
      ;;
  esac
  shift
done

if [[ -z "$URL" ]]; then
  INTERACTIVE=true
  read -r -p "App Url: " URL || die "could not read the URL."
fi

validate_url "$URL" || die "provide a valid http:// or https:// URL."

HOST=$(url_host "$URL")
[[ -n "$HOST" ]] || die "could not identify the URL domain."
DEFAULT_TITLE=$(default_title "$HOST")

if "$INTERACTIVE" && [[ -z "$TITLE" ]]; then
  read -r -p "App name [\"$DEFAULT_TITLE\"]: " TITLE || die "could not read the name."
fi
TITLE=${TITLE:-"$DEFAULT_TITLE"}
[[ "$TITLE" != *$'\n'* && "$TITLE" != *$'\r'* ]] || die "the name cannot contain line breaks."

if "$INTERACTIVE" && [[ -z "$DESCRIPTION" ]]; then
  read -r -p "App description [\"$HOST\"]: " DESCRIPTION || die "could not read the description."
fi
DESCRIPTION=${DESCRIPTION:-"Web app for $HOST"}
[[ "$DESCRIPTION" != *$'\n'* && "$DESCRIPTION" != *$'\r'* ]] || die "the description cannot contain line breaks."

if "$INTERACTIVE" && [[ -z "$ICON" ]]; then
  read -r -p "App icon [URL for download or image file path to copy. Empty for system default.]: " ICON || die "could not read the icon."
fi

find_browser || die "Google Chrome or Chromium was not found in PATH nor installed via Flatpak."
APP_ID="webapp-$(slugify "$HOST")-$(url_hash "$URL")"
DESKTOP_FILE="$APPLICATIONS_DIR/$APP_ID.desktop"
ICON_TARGET=""

mkdir -p "$APPLICATIONS_DIR"

if [[ -n "$ICON" ]]; then
  mkdir -p "$ICONS_DIR"
  ICON_TEMP=$(mktemp "$ICONS_DIR/.${APP_ID}.XXXXXX")
  trap 'rm -f "$ICON_TEMP"' EXIT

  if [[ "$ICON" =~ ^https?:// ]]; then
    fetch_url "$ICON" "$ICON_TEMP" || die "could not download the icon: $ICON"
  else
    if [[ "$ICON" == "~/"* ]]; then
      ICON="$HOME/${ICON:2}"
    fi
    [[ -f "$ICON" && -r "$ICON" ]] || die "the local icon does not exist or cannot be read: $ICON"
    cp "$ICON" "$ICON_TEMP"
  fi

  store_icon "$ICON_TEMP" "$ICON" || die "the given file is not a usable icon: $ICON"
  trap - EXIT
else
  mapfile -t FAVICON_URLS < <(favicon_candidates "$URL")
  if ((${#FAVICON_URLS[@]})); then
    mkdir -p "$ICONS_DIR"
    for favicon_url in "${FAVICON_URLS[@]}"; do
      ICON_TEMP=$(mktemp "$ICONS_DIR/.${APP_ID}.XXXXXX")
      if fetch_url "$favicon_url" "$ICON_TEMP" && store_icon "$ICON_TEMP" "$favicon_url"; then
        break
      fi
      rm -f "$ICON_TEMP"
    done
  fi
  if [[ -z "$ICON_TARGET" ]]; then
    rm -f \
      "$ICONS_DIR/$APP_ID".png \
      "$ICONS_DIR/$APP_ID".svg \
      "$ICONS_DIR/$APP_ID".ico \
      "$ICONS_DIR/$APP_ID".webp \
      "$ICONS_DIR/$APP_ID".jpg \
      "$ICONS_DIR/$APP_ID".jpeg \
      "$ICONS_DIR/$APP_ID".gif
    printf 'Warning: favicon not found; using the system default icon.\n' >&2
  fi
fi

DESKTOP_TEMP=$(mktemp "$APPLICATIONS_DIR/.${APP_ID}.XXXXXX")
trap 'rm -f "$DESKTOP_TEMP"' EXIT

{
  printf '%s\n' '[Desktop Entry]'
  printf '%s\n' 'Version=1.0'
  printf '%s\n' 'Type=Application'
  printf 'Name=%s\n' "$(escape_desktop_value "$TITLE")"
  printf 'Comment=%s\n' "$(escape_desktop_value "$DESCRIPTION")"
  printf 'Exec='
  printf '%s ' "${BROWSER_ARGS[@]}"
  printf -- '--app="%s"\n' "$(escape_desktop_value "$URL")"
  if [[ -n "$ICON_TARGET" ]]; then
    printf 'Icon=%s\n' "$(escape_desktop_value "$ICON_TARGET")"
  else
    printf '%s\n' 'Icon=web-browser'
  fi
  printf '%s\n' 'Terminal=false'
  printf '%s\n' 'Categories=Network;WebBrowser;'
  printf '%s\n' 'StartupNotify=true'
  printf '\n%s' "$INSTALLER_MARKER"
} >"$DESKTOP_TEMP"

mv -f "$DESKTOP_TEMP" "$DESKTOP_FILE"
chmod 644 "$DESKTOP_FILE"
trap - EXIT

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APPLICATIONS_DIR" >/dev/null 2>&1 || true
fi

printf 'Webapp created successfully.\n'
printf '> Name: %s\n' "$TITLE"
printf '> Launcher: %s\n' "$DESKTOP_FILE"
printf '\nThanks for using create-webapp (%s). It'\''s free and open source. Enjoy!\n' "$VERSION"
