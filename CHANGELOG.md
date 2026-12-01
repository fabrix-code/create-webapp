# Changelog

Todas as mudanças relevantes deste projeto são documentadas neste arquivo.

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e o projeto adota o [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [0.1.0] - 2026-12-01

### Adicionado

- Criação de lançadores `.desktop` para abrir sites como aplicativos
  independentes no Google Chrome ou Chromium, com suporte a instalações
  Flatpak.
- Modo interativo quando `--url` não é informado.
- Opções `--url`, `--title`, `--desc` e `--icon`.
- Descoberta automática de favicon, com suporte a URLs absolutas e relativas,
  fallback para `/favicon.ico` e conversão de ICO para PNG via ImageMagick.
- Subcomando `list` para listar web apps instalados, com marcação dos criados
  por este projeto.
- Subcomando `remove` para excluir um web app e o ícone associado.
- Flag `--version`.

[0.1.0]: https://github.com/fabrix-code/create-webapp/releases/tag/v0.1.0
