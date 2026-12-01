#!/usr/bin/env bash
#
# Monta os artefatos de release em dist/.
#
# Uso: scripts/build-dist.sh VERSION [--skip-tests]
#
# Gera o tarball versionado, uma cópia com nome estável (usada por
# /releases/latest/download/) e o arquivo de checksums.

set -euo pipefail

version=${1:?uso: $0 VERSION (ex.: 0.1.0)}
version=${version#v}
skip_tests=false

if [[ ${2:-} == "--skip-tests" ]]; then
  skip_tests=true
fi

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

if ! grep -Fqx "readonly VERSION=\"$version\"" create_web_app.sh; then
  printf 'ERRO: VERSION do script não é %s\n' "$version" >&2
  exit 1
fi

if ! $skip_tests; then
  ./tests/test_create_web_app.sh
fi

name="create-webapp-bash-$version"
latest="create-webapp.tar.gz"
stage="build/$name"

rm -rf build dist
mkdir -p "$stage" dist

install -m 0755 create_web_app.sh "$stage/create-webapp"
install -m 0644 README.md CHANGELOG.md LICENSE "$stage/"

tar -C build -czf "dist/$name.tar.gz" "$name"
cp "dist/$name.tar.gz" "dist/$latest"

(
  cd dist
  sha256sum "$name.tar.gz" "$latest" >SHA256SUMS
)

printf 'Artefatos gerados em dist/:\n'
ls -1 dist
