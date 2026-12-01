# create-webapp

Código totalmente desenvolvido por LLM vibe coding.

Cria lançadores de menu para abrir sites como aplicativos independentes no
Google Chrome ou Chromium.

O projeto usa o padrão XDG e não requer privilégios de administrador.

## Requisitos

- Bash 4 ou superior;
- Google Chrome ou Chromium disponível no `PATH`, ou instalado via Flatpak
  (`com.google.Chrome` ou `org.chromium.Chromium`);
- `file`, para validar o tipo de imagem baixado;
- `curl` ou `wget` para descobrir e baixar o favicon automaticamente, ou ao
  usar um ícone hospedado em URL;
- opcionalmente, ImageMagick (`magick` ou `convert`) para converter arquivos
  ICO em PNG.

## Instalação

Instale no diretório atual com:

```bash
curl -fsSL https://raw.githubusercontent.com/fabrix-code/create-webapp/main/install.sh | bash
```

O instalador baixa a release oficial do GitHub, confere o `SHA256SUMS` antes de
extrair, copia o executável para o diretório atual e cria o lançador
`fabrix-code_create-webapp.desktop` no menu do sistema. O lançador usa o caminho
absoluto do executável e funciona mesmo sem `--export-path`. O instalador não usa
`sudo` e se recusa a rodar como root.

Todas as opções são opcionais:

| Opção | Descrição |
| --- | --- |
| `--version=latest\|vX.Y.Z` | Release a instalar. Padrão: `latest`. |
| `--install-dir=PATH` | Diretório do executável. Padrão: diretório atual. |
| `--export-path` | Tenta criar um link simbólico em um diretório do `PATH`. Sem um diretório gravável, oferece adicionar o diretório de instalação ao profile do shell, mostrando o caminho antes de confirmar. |
| `--icon=URL\|PATH` | Imagem baixada ou arquivo local usado como ícone do aplicativo. |
| `--silent` | Não produz saída. Continua tentando o link simbólico, mas não altera o `PATH` do usuário. |

Para passar opções pelo `curl`:

```bash
curl -fsSL https://raw.githubusercontent.com/fabrix-code/create-webapp/main/install.sh |
  bash -s -- --version=v0.1.1 --install-dir="$HOME/.local/bin" --export-path
```

Para rodar direto do código-fonte, use `./create_web_app.sh` (veja [Uso](#uso)).

## Uso

Torne o script executável:

```bash
chmod +x create_web_app.sh
```

Crie um aplicativo sem interação:

```bash
./create_web_app.sh \
  --url=https://mail.google.com \
  --title=Gmail \
  --desc='E-mail pessoal' \
  --icon=https://example.com/gmail.png
```

Todos os parâmetros são opcionais. Quando `--url` não é informado, o script
entra em modo interativo e pergunta a URL, o título, a descrição e o ícone:

```bash
./create_web_app.sh
```

O título é opcional: sem `--title` (ou com uma resposta vazia no modo
interativo), o nome exibido no menu será o domínio da URL, sem o prefixo
`www.` e com a primeira letra em maiúscula.

```bash
./create_web_app.sh --url=https://calendar.google.com
```

## Opções

| Opção | Descrição |
| --- | --- |
| `--url=URL` | URL `http://` ou `https://` do site. |
| `--title=TÍTULO` | Nome exibido para o aplicativo. O padrão é o domínio. |
| `--desc=DESCRIÇÃO` | Conteúdo do campo `Comment`. O padrão é `Web app for <domínio>`. |
| `--icon=URL\|CAMINHO` | URL `http(s)` ou caminho local para um ícone. Tem prioridade sobre a descoberta automática. |
| `--help` | Mostra a ajuda do script. |
| `--version` | Mostra a versão do programa. |

## Listar web apps

Para listar os lançadores de Chrome ou Chromium em modo aplicativo:

```bash
./create_web_app.sh list
```

O comando percorre todos os arquivos `.desktop` do diretório de aplicações
XDG e reconhece os que possuem um `Exec` com Chrome/Chromium e `--app`. Os
resultados seguem a ordem padrão dos arquivos e não dependem do nome do
arquivo:

```text
1)  Foo Bar App
2)* Youtube.com

Apps installed with create-webapp are marked with "*".
```

O asterisco indica que o arquivo termina com o marcador
`#fabrix-code/create-webapp`, adicionado pelo script. O marcador é apenas
informativo; não determina se um arquivo será listado.

## Remover web apps

Para escolher um web app da listagem interativamente:

```bash
./create_web_app.sh remove
```

O script exibe a mesma listagem de `list` e pede o ID a remover. Também é
possível informar o ID diretamente:

```bash
./create_web_app.sh remove 2
```

A remoção exclui o arquivo `.desktop` e, quando o ícone está armazenado em
`~/.local/share/icons/webapps`, também remove o arquivo de imagem associado.

## Ícone e favicon

Quando `--icon` é omitido, o script tenta descobrir o favicon do site no
HTML, procurando por tags como:

```html
<link rel="icon" href="/favicon.svg">
<link rel="shortcut icon" href="/favicon.ico">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
```

URLs absolutas e relativas são suportadas. Se não encontrar uma dessas tags,
o script tenta `<origem-da-url>/favicon.ico`. O arquivo encontrado é salvo no
diretório de ícones do web app e referenciado pelo lançador.

São aceitos PNG, SVG, ICO, WebP, JPEG e GIF. ICO é convertido para PNG se
ImageMagick estiver disponível; caso contrário, o arquivo ICO original é
preservado. Se o favicon não estiver disponível, não puder ser baixado ou não
for uma imagem válida, o lançador usa o fallback do tema do sistema:

```ini
Icon=web-browser
```

Sites que definem ícones exclusivamente via JavaScript, usam `data:` URLs ou
dependem de uma tag HTML `<base>` podem não ter o favicon detectado. Nesses
casos, informe `--icon` manualmente.

## Arquivos gerados

Por padrão, os arquivos são instalados em:

```text
~/.local/share/applications/webapp-<domínio>-<id>.desktop
~/.local/share/icons/webapps/webapp-<domínio>-<id>.<extensão>
```

Se `XDG_DATA_HOME` estiver definido, ele é usado no lugar de
`~/.local/share`. O identificador inclui um resumo da URL, então aplicativos
para caminhos diferentes no mesmo domínio não entram em conflito.

Depois de criado, procure o título escolhido no menu do sistema. O lançador
abre uma janela de aplicativo usando `--app=URL` no Chrome ou Chromium. Para
instalações Flatpak, o lançador usa `flatpak run <id-do-app> --app=URL`.

## Testes

```bash
chmod +x tests/test_create_web_app.sh
./tests/test_create_web_app.sh
```
