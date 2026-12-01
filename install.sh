#!/usr/bin/env bash
#
# Instala o create-webapp a partir das releases oficiais do GitHub.
#
# Uso:
#   curl -fsSL https://raw.githubusercontent.com/fabrix-code/create-webapp/main/install.sh | bash
#   curl -fsSL ... | bash -s -- --version=v0.1.1 --install-dir="$HOME/.local/bin" --export-path

set -euo pipefail
umask 077

readonly REPO="fabrix-code/create-webapp"
readonly RELEASES="https://github.com/$REPO/releases"
readonly EXECUTABLE="create-webapp"
readonly DESKTOP_NAME="fabrix-code_create-webapp.desktop"

VERSION=latest
INSTALL_DIR=""
EXPORT_PATH=false
ICON=""
SILENT=false

# O --silent também precisa silenciar erros de argumentos.
for arg in "$@"; do
  if [[ $arg == --silent ]]; then
    SILENT=true
  fi
done
if $SILENT; then
  exec >/dev/null 2>&1
fi

log() { if ! $SILENT; then printf '%s\n' "$*"; fi; }
warn() { if ! $SILENT; then printf 'warning: %s\n' "$*" >&2; fi; }
die() { if ! $SILENT; then printf 'error: %s\n' "$*" >&2; fi; exit 1; }

((BASH_VERSINFO[0] >= 4)) || die "bash 4 or newer is required"

usage() {
  cat <<'EOF'
Usage: install.sh [options]

Installs create-webapp from GitHub releases.

Options:
  --version=latest|vX.Y.Z  Release to install (default: latest).
  --install-dir=PATH       Install directory (default: current directory).
  --export-path            Try to make create-webapp available through PATH.
  --icon=URL|PATH          Image used as the application icon.
  --silent                 Suppress all output.
  -h, --help               Show this help.
EOF
}

while (($#)); do
  case $1 in
    --version=*)
      VERSION=${1#*=}
      [[ -n $VERSION ]] || die "--version requires a value"
      ;;
    --install-dir=*)
      INSTALL_DIR=${1#*=}
      [[ -n $INSTALL_DIR ]] || die "--install-dir requires a path"
      ;;
    --export-path)
      EXPORT_PATH=true
      ;;
    --icon=*)
      ICON=${1#*=}
      [[ -n $ICON ]] || die "--icon requires a URL or path"
      ;;
    --silent)
      SILENT=true
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1"
      ;;
  esac
  shift
done

[[ $VERSION == latest || $VERSION =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
  die "invalid --version; use latest or vX.Y.Z"

((EUID != 0)) || die "do not run this installer as root"

[[ -n ${HOME:-} && $HOME == /* ]] || die "HOME is not set to an absolute path"
[[ $HOME != *[[:cntrl:]]* ]] || die "HOME contains invalid characters"

for cmd in curl sha256sum tar stat; do
  command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
done

invocation_dir=$(pwd -P) || die "cannot determine the current directory"

if [[ -z $INSTALL_DIR ]]; then
  INSTALL_DIR=$invocation_dir
else
  case $INSTALL_DIR in
    "~") INSTALL_DIR=$HOME ;;
    "~"/*) INSTALL_DIR=$HOME/${INSTALL_DIR#"~/"} ;;
    /*) ;;
    *) INSTALL_DIR=$invocation_dir/$INSTALL_DIR ;;
  esac
fi

[[ $INSTALL_DIR != *[[:cntrl:]]* ]] || die "install directory contains invalid characters"
[[ $INSTALL_DIR != *=* ]] || die "install directory cannot contain '='"
mkdir -p -- "$INSTALL_DIR" || die "cannot create $INSTALL_DIR"
INSTALL_DIR=$(cd "$INSTALL_DIR" && pwd -P) || die "cannot access $INSTALL_DIR"
[[ -w $INSTALL_DIR ]] || die "install directory is not writable: $INSTALL_DIR"

install_mode=$(stat -c '%a' -- "$INSTALL_DIR") || die "cannot inspect $INSTALL_DIR"
if (( (8#$install_mode & 0002) != 0 && (8#$install_mode & 01000) == 0 )); then
  die "refusing to install into a world-writable directory: $INSTALL_DIR"
fi
if (( (8#$install_mode & 0020) != 0 && (8#$install_mode & 01000) == 0 )); then
  warn "install directory is writable by its group: $INSTALL_DIR"
fi

data_home=${XDG_DATA_HOME:-$HOME/.local/share}
[[ $data_home == /* ]] || data_home=$HOME/.local/share
[[ $data_home != *[[:cntrl:]]* ]] || die "XDG_DATA_HOME contains invalid characters"
applications_dir=$data_home/applications

tmp_root=${TMPDIR:-/tmp}
[[ $tmp_root == /* && -d $tmp_root ]] || tmp_root=/tmp
workdir=$(mktemp -d "$tmp_root/create-webapp.XXXXXX") || die "cannot create a temporary directory"
tmp_bin=""
tmp_desktop=""
tmp_icon=""

cleanup() {
  if [[ -n $tmp_bin ]]; then rm -f -- "$tmp_bin"; fi
  if [[ -n $tmp_desktop ]]; then rm -f -- "$tmp_desktop"; fi
  if [[ -n $tmp_icon ]]; then rm -f -- "$tmp_icon"; fi
  rm -rf -- "$workdir"
}
trap cleanup EXIT

fetch() {
  local url=$1 output=$2 max_size=$3 proto=$4
  curl --fail --silent --show-error --location \
    --proto "$proto" --proto-redir '=https' --tlsv1.2 \
    --connect-timeout 10 --max-time 120 --retry 2 \
    --max-filesize "$max_size" --output "$output" -- "$url"
}

if [[ $VERSION == latest ]]; then
  release_url=$RELEASES/latest/download
  asset=create-webapp.tar.gz
else
  release_url=$RELEASES/download/$VERSION
  asset=create-webapp-bash-${VERSION#v}.tar.gz
fi

fetch "$release_url/SHA256SUMS" "$workdir/SHA256SUMS" 1048576 '=https' ||
  die "cannot download SHA256SUMS"
fetch "$release_url/$asset" "$workdir/$asset" 10485760 '=https' ||
  die "cannot download $asset"

expected=$(awk -v name="$asset" '$2 == name { print $1; exit }' "$workdir/SHA256SUMS")
expected=${expected,,}
[[ $expected =~ ^[0-9a-f]{64}$ ]] || die "invalid SHA256SUMS"
actual=$(sha256sum -- "$workdir/$asset") || die "cannot checksum $asset"
actual=${actual%% *}
[[ $actual == "$expected" ]] || die "checksum mismatch for $asset"

mkdir -p -- "$workdir/src"
member=$(tar -tzf "$workdir/$asset" |
  awk '/^[^\/]+\/create-webapp$/ { found=$0; count++ } END { if (count == 1) print found; else exit 1 }') ||
  die "unexpected archive layout"
tar --no-same-owner --no-same-permissions -xzf "$workdir/$asset" \
  -C "$workdir/src" --strip-components=1 -- "$member" ||
  die "cannot extract $asset"
[[ -f $workdir/src/create-webapp && ! -L $workdir/src/create-webapp ]] ||
  die "unexpected executable in $asset"

target=$INSTALL_DIR/$EXECUTABLE
[[ ! -d $target ]] || die "install target is a directory: $target"
if [[ -e $target && ! -O $target ]]; then
  die "refusing to replace a file not owned by you: $target"
fi

tmp_bin=$(mktemp "$INSTALL_DIR/.create-webapp.XXXXXX") || die "cannot write to $INSTALL_DIR"
install -m 0755 -- "$workdir/src/create-webapp" "$tmp_bin" || die "cannot install executable"
mv -fT -- "$tmp_bin" "$target" || die "cannot install executable"
tmp_bin=""
[[ -x $target ]] || die "installed executable is not executable: $target"

icon_value=system-software-install
icon_extension() {
  local file=$1 magic
  magic=$(od -An -tx1 -N12 -- "$file" | tr -d ' \n') || return 1
  case $magic in
    89504e470d0a1a0a*) printf 'png\n' ;;
    ffd8ff*) printf 'jpg\n' ;;
    47494638*) printf 'gif\n' ;;
    52494646????????57454250*) printf 'webp\n' ;;
    00000100*) printf 'ico\n' ;;
    424d*) printf 'bmp\n' ;;
    *)
      if head -c 4096 -- "$file" | grep -aqi '<svg'; then
        printf 'svg\n'
      else
        return 1
      fi
      ;;
  esac
}

if [[ -n $ICON ]]; then
  case $ICON in
    http://*|https://*)
      fetch "$ICON" "$workdir/icon" 5242880 '=http,https' || die "cannot download icon"
      icon_source=$workdir/icon
      ;;
    *://*)
      die "unsupported icon URL: $ICON"
      ;;
    *)
      case $ICON in
        "~") icon_source=$HOME ;;
        "~"/*) icon_source=$HOME/${ICON#"~/"} ;;
        *) icon_source=$ICON ;;
      esac
      [[ -f $icon_source && -r $icon_source ]] || die "icon is not a readable file: $ICON"
      ;;
  esac

  ext=$(icon_extension "$icon_source") || die "unsupported icon format"
  mkdir -p -- "$data_home/icons" || die "cannot create icon directory"
  icon_value=$data_home/icons/fabrix-code_create-webapp.$ext
  tmp_icon=$(mktemp "$data_home/icons/.create-webapp.XXXXXX") || die "cannot write icon"
  cp -- "$icon_source" "$tmp_icon" || die "cannot copy icon"
  chmod 0644 "$tmp_icon" || die "cannot set icon permissions"
  mv -fT -- "$tmp_icon" "$icon_value" || die "cannot install icon"
  tmp_icon=""
fi

desktop_value() {
  local value=$1
  value=${value//\\/\\\\}
  printf '%s' "$value"
}

desktop_exec() {
  local value=$1 dollar='\\$'
  # O valor sofre unescape de string antes do unescape de Exec.
  value=${value//\\/\\\\}
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  value=${value//\`/\\\`}
  value=${value//\$/"$dollar"}
  value=${value//%/%%}
  printf '"%s"' "$value"
}

mkdir -p -- "$applications_dir" || die "cannot create $applications_dir"
desktop_file=$applications_dir/$DESKTOP_NAME
tmp_desktop=$(mktemp "$applications_dir/.fabrix-code_create-webapp.XXXXXX") ||
  die "cannot write desktop entry"

{
  printf '%s\n' '[Desktop Entry]'
  printf '%s\n' 'Version=1.0'
  printf '%s\n' 'Type=Application'
  printf '%s\n' 'Name=Create WebApp'
  printf '%s\n' 'Comment=Creates an entry in system menu for a website that will runs as a normal app. It is based on Chrome/Chromium browsers.'
  printf 'Exec=%s\n' "$(desktop_exec "$target")"
  printf 'TryExec=%s\n' "$(desktop_value "$target")"
  printf 'Icon=%s\n' "$(desktop_value "$icon_value")"
  printf '%s\n' 'Terminal=true'
  printf '%s\n' 'Categories=Utility;System;WebBrowser;'
  printf '%s\n' 'StartupNotify=true'
  printf '\n%s\n' '#fabrix-code/create-webapp'
} >"$tmp_desktop" || die "cannot write desktop entry"

chmod 0644 "$tmp_desktop" || die "cannot set desktop entry permissions"
mv -fT -- "$tmp_desktop" "$desktop_file" || die "cannot install desktop entry"
tmp_desktop=""

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$applications_dir" >/dev/null 2>&1 || true
fi

path_contains() {
  local dir=$1
  [[ :$PATH: == *":$dir:"* ]]
}

safe_path_dir() {
  local dir mode
  local IFS=:
  for dir in $PATH; do
    [[ -n $dir && $dir == /* ]] || continue
    dir=$(cd "$dir" 2>/dev/null && pwd -P) || continue
    [[ -d $dir && -w $dir && -O $dir ]] || continue
    mode=$(stat -c '%a' -- "$dir" 2>/dev/null) || continue
    (( (8#$mode & 0022) == 0 )) || continue
    if [[ ! $dir -ef $INSTALL_DIR ]]; then
      [[ ! -e $dir/$EXECUTABLE || -L $dir/$EXECUTABLE ]] || continue
    fi
    printf '%s\n' "$dir"
    return 0
  done
  return 1
}

has_tty() {
  { true </dev/tty; } 2>/dev/null
}

ask_yes() {
  local answer
  has_tty || return 1
  { printf '%s [y/N] ' "$1" >/dev/tty; } 2>/dev/null || return 1
  { read -r answer </dev/tty; } 2>/dev/null || return 1
  [[ $answer == [yY] || $answer == [yY][eE][sS] ]]
}

posix_quote() {
  local value=$1
  value=${value//\'/\'\\\'\'}
  printf "'%s'" "$value"
}

fish_quote() {
  local value=$1
  value=${value//\\/\\\\}
  value=${value//\'/\\\'}
  printf "'%s'" "$value"
}

link_path=""
user_rc=""

link_into_path() {
  local dir link
  dir=$(safe_path_dir) || return 1
  [[ ! $dir -ef $INSTALL_DIR ]] || return 0

  link=$dir/$EXECUTABLE
  if [[ -e $link && ! -L $link ]]; then
    warn "not replacing a non-symlink: $link"
    return 1
  fi
  ln -sfn -- "$target" "$link" || {
    warn "cannot create symlink: $link"
    return 1
  }
  link_path=$link
}

add_to_path() {
  local shell rc quoted line
  shell=${SHELL:-/bin/sh}
  shell=${shell##*/}

  case $shell in
    bash) rc=$HOME/.bashrc ;;
    zsh) rc=${ZDOTDIR:-$HOME}/.zshrc ;;
    fish) rc=${XDG_CONFIG_HOME:-$HOME/.config}/fish/config.fish ;;
    *) rc=$HOME/.profile ;;
  esac

  ask_yes "Add $INSTALL_DIR to PATH in $rc?" || return 1
  mkdir -p -- "$(dirname -- "$rc")" || {
    warn "cannot create the directory for $rc"
    return 1
  }

  if [[ $shell == fish ]]; then
    quoted=$(fish_quote "$INSTALL_DIR")
    line="set -gx PATH $quoted \$PATH"
  else
    quoted=$(posix_quote "$INSTALL_DIR")
    line="export PATH=$quoted\${PATH:+:\$PATH}"
  fi

  if ! grep -Fqx -- "$line" "$rc" 2>/dev/null; then
    printf '\n# fabrix-code/create-webapp\n%s\n' "$line" >>"$rc" || {
      warn "cannot update $rc"
      return 1
    }
  fi
  user_rc=$rc
}

log "Installed: $target"
log "Launcher: $desktop_file"

if $EXPORT_PATH; then
  if link_into_path; then
    if [[ -n $link_path ]]; then
      log "Linked: $link_path"
    fi
  elif path_contains "$INSTALL_DIR"; then
    :
  elif $SILENT; then
    :
  elif [[ $INSTALL_DIR == *:* ]]; then
    warn "cannot add a directory containing ':' to PATH"
  elif ! has_tty; then
    warn "cannot prompt; add $INSTALL_DIR to PATH manually"
  elif add_to_path; then
    log "PATH updated in $user_rc"
  fi
fi
