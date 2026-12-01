#!/usr/bin/env bash

set -euo pipefail

readonly PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly SCRIPT="$PROJECT_DIR/create_web_app.sh"
readonly TEST_DIR="$(mktemp -d)"
readonly INSTALLER_MARKER="#fabrix-code/create-webapp"

cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

fail() {
  printf 'FALHOU: %s\n' "$*" >&2
  exit 1
}

assert_contains() {
  local expected=$1
  local file=$2
  grep -Fqx -- "$expected" "$file" >/dev/null || fail "não encontrou '$expected' em $file"
}

create_mock_browser() {
  mkdir -p "$TEST_DIR/bin"
  cat >"$TEST_DIR/bin/google-chrome" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$TEST_DIR/bin/google-chrome"
}

create_mock_curl() {
  cat >"$TEST_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash

set -euo pipefail

output=""
url=""
while (($#)); do
  case $1 in
    --output)
      output=$2
      shift 2
      ;;
    --output=*)
      output=${1#--output=}
      shift
      ;;
    http://*|https://*)
      url=$1
      shift
      ;;
    *)
      shift
      ;;
  esac
done

case "$url" in
  https://favicon.example/app)
    printf '<link rel="icon" href="/assets/favicon.svg">' >"$output"
    ;;
  https://favicon.example/assets/favicon.svg)
    printf '<svg id="favicon"></svg>' >"$output"
    ;;
  https://relative.example/area/page)
    printf '<link href="icons/site.svg" rel="shortcut icon">' >"$output"
    ;;
  https://relative.example/area/icons/site.svg)
    printf '<svg id="relative"></svg>' >"$output"
    ;;
  https://absolute.example/page)
    printf '<link rel="icon" href="https://cdn.example/images/site.svg">' >"$output"
    ;;
  https://cdn.example/images/site.svg)
    printf '<svg id="absolute"></svg>' >"$output"
    ;;
  https://fallback.example)
    printf '<html><head></head></html>' >"$output"
    ;;
  https://fallback.example/favicon.ico)
    printf '<svg id="fallback"></svg>' >"$output"
    ;;
  */favicon.ico)
    exit 22
    ;;
  *)
    printf '<html><head></head></html>' >"$output"
    ;;
esac
EOF
  chmod +x "$TEST_DIR/bin/curl"
}

run_script() {
  PATH="$TEST_DIR/bin:$PATH" XDG_DATA_HOME="$TEST_DIR/data" "$SCRIPT" "$@"
}

run_flatpak_script() {
  PATH="$TEST_DIR/flatpak-bin:/usr/bin:/bin" XDG_DATA_HOME="$TEST_DIR/flatpak-data" "$SCRIPT" "$@"
}

run_list() {
  PATH="$TEST_DIR/bin:$PATH" XDG_DATA_HOME="$TEST_DIR/list-data" "$SCRIPT" list
}

create_mock_browser
create_mock_curl

"$SCRIPT" --help | grep -Fq 'Uso:' || fail 'a ajuda não foi exibida'
expected_version=$(sed -n 's/^readonly VERSION="\(.*\)"$/\1/p' "$SCRIPT")
[[ -n "$expected_version" ]] || fail 'não foi possível ler a VERSION do script'
[[ "$("$SCRIPT" --version)" == "create-webapp $expected_version" ]] || fail 'a versão não foi exibida corretamente'
empty_list=$(run_list)
[[ "$empty_list" == $'\nApps installed with create-webapp are marked with "*".' ]] || fail 'a listagem vazia está incorreta'

if run_script --url=ftp://example.com >/dev/null 2>&1; then
  fail 'uma URL não HTTP(S) foi aceita'
fi

run_script --url=https://www.example.com/path
desktop_file=$(find "$TEST_DIR/data/applications" -name '*.desktop' -print -quit)
[[ -n "$desktop_file" ]] || fail 'o arquivo .desktop não foi criado'
assert_contains 'Name=Example.com' "$desktop_file"
assert_contains 'Comment=Web app para www.example.com' "$desktop_file"
assert_contains 'Exec='"$TEST_DIR"'/bin/google-chrome --app="https://www.example.com/path"' "$desktop_file"
assert_contains 'Icon=web-browser' "$desktop_file"
[[ "$(tail -c $(( ${#INSTALLER_MARKER} + 2 )) "$desktop_file")" == $'\n\n'"$INSTALLER_MARKER" ]] || fail 'o marcador não é o último conteúdo do arquivo'

local_icon="$TEST_DIR/source-icon.svg"
printf '<svg></svg>\n' >"$local_icon"
run_script --url=https://icon.example --title='Ícone de teste' --desc='Descrição de teste' --icon="$local_icon"
icon_desktop_file=$(grep -rl '^Name=Ícone de teste$' "$TEST_DIR/data/applications" || true)
icon_file=$(sed -n 's/^Icon=//p' "$icon_desktop_file")
[[ -n "$icon_file" ]] || fail 'o ícone local não foi copiado'
cmp -s "$local_icon" "$icon_file" || fail 'o ícone copiado é diferente do original'
assert_contains 'Comment=Descrição de teste' "$icon_desktop_file"

run_script --url=https://favicon.example/app
favicon_desktop_file=$(grep -rl '^Name=Favicon.example$' "$TEST_DIR/data/applications" || true)
favicon_file=$(sed -n 's/^Icon=//p' "$favicon_desktop_file")
grep -Fq 'id="favicon"' "$favicon_file" || fail 'o favicon declarado no HTML não foi usado'

run_script --url=https://relative.example/area/page
relative_desktop_file=$(grep -rl '^Name=Relative.example$' "$TEST_DIR/data/applications" || true)
relative_file=$(sed -n 's/^Icon=//p' "$relative_desktop_file")
grep -Fq 'id="relative"' "$relative_file" || fail 'um favicon com URL relativa não foi resolvido'

run_script --url=https://absolute.example/page
absolute_desktop_file=$(grep -rl '^Name=Absolute.example$' "$TEST_DIR/data/applications" || true)
absolute_file=$(sed -n 's/^Icon=//p' "$absolute_desktop_file")
grep -Fq 'id="absolute"' "$absolute_file" || fail 'um favicon com URL absoluta não foi usado'

run_script --url=https://fallback.example
fallback_desktop_file=$(grep -rl '^Name=Fallback.example$' "$TEST_DIR/data/applications" || true)
fallback_file=$(sed -n 's/^Icon=//p' "$fallback_desktop_file")
grep -Fq 'id="fallback"' "$fallback_file" || fail 'o fallback /favicon.ico não foi usado'

printf 'https://interactive.example\n\n\n\n' | run_script
interactive_file=$(grep -rl '^Name=Interactive.example$' "$TEST_DIR/data/applications" || true)
[[ -n "$interactive_file" ]] || fail 'o modo interativo não criou o lançador esperado'

mkdir -p "$TEST_DIR/flatpak-bin"
ln -s "$TEST_DIR/bin/curl" "$TEST_DIR/flatpak-bin/curl"
cat >"$TEST_DIR/flatpak-bin/flatpak" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == "info" && "$2" == "com.google.Chrome" ]]
EOF
chmod +x "$TEST_DIR/flatpak-bin/flatpak"

run_flatpak_script --url=https://flatpak.example
flatpak_file=$(find "$TEST_DIR/flatpak-data/applications" -name '*.desktop' -print -quit)
[[ -n "$flatpak_file" ]] || fail 'o lançador Flatpak não foi criado'
assert_contains "Exec=$TEST_DIR/flatpak-bin/flatpak run com.google.Chrome --app=\"https://flatpak.example\"" "$flatpak_file"

mkdir -p "$TEST_DIR/list-data/applications"
cat >"$TEST_DIR/list-data/applications/alpha.desktop" <<'EOF'
[Desktop Entry]
Name=Foo Bar App
Exec=/usr/bin/google-chrome --app=https://foo.example
EOF
cat >"$TEST_DIR/list-data/applications/middle.desktop" <<'EOF'
[Desktop Entry]
Name=BarbazApp
Exec=chromium --app https://barbaz.example
EOF
cat >"$TEST_DIR/list-data/applications/not-a-webapp.desktop" <<'EOF'
[Desktop Entry]
Name=Ignored App
Exec=firefox https://ignored.example
EOF
printf '[Desktop Entry]\nName=Youtube.com\nExec=flatpak run com.google.Chrome --app=https://youtube.example\n\n%s' "$INSTALLER_MARKER" >"$TEST_DIR/list-data/applications/z-marked.desktop"

list_output=$(run_list)
expected_list=$'1)  Foo Bar App\n2)  BarbazApp\n3)* Youtube.com\n\nApps installed with create-webapp are marked with "*".'
[[ "$list_output" == "$expected_list" ]] || fail 'a listagem de web apps está incorreta'

setup_remove_data() {
  local data_dir=$1

  mkdir -p "$data_dir/applications" "$data_dir/icons/webapps"
  printf '[Desktop Entry]\nName=Alpha App\nExec=/usr/bin/google-chrome --app=https://alpha.example\n\n%s' "$INSTALLER_MARKER" >"$data_dir/applications/alpha.desktop"
  printf '[Desktop Entry]\nName=Beta App\nExec=chromium --app https://beta.example\nIcon=%s/icons/webapps/beta.png\n\n%s' "$data_dir" "$INSTALLER_MARKER" >"$data_dir/applications/beta.desktop"
  printf '<svg></svg>\n' >"$data_dir/icons/webapps/beta.png"
}

run_remove() {
  local data_dir=$1
  shift
  PATH="$TEST_DIR/bin:$PATH" XDG_DATA_HOME="$data_dir" "$SCRIPT" remove "$@"
}

remove_data="$TEST_DIR/remove-data"
setup_remove_data "$remove_data"
remove_output=$(run_remove "$remove_data" 2)
grep -Fq 'Web app removido: Beta App' <<<"$remove_output" || fail 'o remove por ID não confirmou a remoção'
[[ ! -e "$remove_data/applications/beta.desktop" ]] || fail 'o lançador do remove por ID não foi excluído'
[[ ! -e "$remove_data/icons/webapps/beta.png" ]] || fail 'o ícone do remove por ID não foi excluído'
remaining_remove_list=$(PATH="$TEST_DIR/bin:$PATH" XDG_DATA_HOME="$remove_data" "$SCRIPT" list)
[[ "$remaining_remove_list" == $'1)* Alpha App\n\nApps installed with create-webapp are marked with "*".' ]] || fail 'a listagem após remove por ID está incorreta'

interactive_remove_data="$TEST_DIR/interactive-remove-data"
setup_remove_data "$interactive_remove_data"
printf '1\n' | run_remove "$interactive_remove_data" >/dev/null
[[ ! -e "$interactive_remove_data/applications/alpha.desktop" ]] || fail 'o remove interativo não excluiu o lançador'
[[ -e "$interactive_remove_data/applications/beta.desktop" ]] || fail 'o remove interativo excluiu o lançador errado'

if run_remove "$remove_data" 99 >/dev/null 2>&1; then
  fail 'um ID fora da listagem foi aceito'
fi

printf 'Todos os testes passaram.\n'
