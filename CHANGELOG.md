# Changelog

Todas as mudanças relevantes deste projeto são documentadas neste arquivo.

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e o projeto adota o [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [Não lançado]

## [0.2.0] - 2026-12-01

### Adicionado

- Script `install.sh` para instalar o executável direto de uma release do
  GitHub com `curl | bash`, com validação de checksum, instalação no diretório
  atual, lançador no menu do sistema, ícone personalizado e exportação opcional
  para o `PATH`.

## [0.1.1] - 2026-12-01

### Alterado

- Mensagens de saída, prompts, ajuda e erros traduzidos para o inglês.
- Mensagem final agora mostra nome, lançador e a versão do programa.
- Descrição padrão do campo `Comment` passou de `Web app para <domínio>` para
  `Web app for <domínio>`.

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

[0.2.0]: https://github.com/fabrix-code/create-webapp/releases/tag/v0.2.0
[0.1.1]: https://github.com/fabrix-code/create-webapp/releases/tag/v0.1.1
[0.1.0]: https://github.com/fabrix-code/create-webapp/releases/tag/v0.1.0
