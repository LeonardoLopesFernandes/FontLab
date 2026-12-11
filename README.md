# FontLab

Conversor e gerenciador de fontes tipográficas para Android, feito em Flutter/Dart, com
processamento local e offline e fallback online opcional.

## Status do desenvolvimento

- Etapas 1–6 concluídas: estrutura, sistema visual, dashboard, navegação, seleção/validação
  de arquivos e motor real de conversão.
- Etapas 7–10 pendentes: gerenciamento, pasta de destino completa, histórico e
  visualizador de fontes.

> Importante: **nenhuma conversão é simulada**. Combinações ainda não suportadas
> retornam explicitamente “não suportado”, sem gerar arquivos falsos.

## O que já funciona

- Dashboard com atalhos, contadores reais e área de recentes.
- Navegação por abas (Início, Converter, Biblioteca, Ajustes).
- Seleção múltipla de arquivos de fonte (`.ttf`, `.otf`, `.woff`, `.woff2`).
- Detecção de formato pela assinatura binária (magic bytes), não pela extensão.
- Validação básica de integridade e aviso quando a extensão diverge do conteúdo.
- Tema claro/escuro/automático (persistido).
- Pasta de destino configurável, com valor padrão `FontLab/Converted Fonts`.
- Histórico persistido das conversões concluídas.
- Fallback online **opcional** via fontconverter.org para formatos que o motor local não
  suporta (ex.: leitura de WOFF2 e CFF2), com consentimento explícito e limite de 15 MB.

## Identidade visual

Interface inspirada em HyperOS/HarmonyOS: cartões arredondados com glassmorphism sutil,
gradientes discretos, tipografia consistente e modo claro/escuro.

## Arquitetura

```
lib/
  app.dart, main.dart
  core/
    constants/        AppInfo
    utils/            formatadores
  data/models/        FontFormat, FontFile, ConversionRecord
  features/
    shell/            AppShell + navegação inferior
    home/             Dashboard
    converter/        Seleção e validação de arquivos
    library/          Histórico
    settings/         Tema, armazenamento, conversão online, dados, sobre
  services/           StorageService, FontFileService, ConversionService,
                      FontConverterOnlineService
  state/              Theme, Converter, Library, Destination, OnlineSettings
                      controllers
  theme/              AppPalette (ThemeExtension), AppTheme, ThemeController
  widgets/            AppBackground, GlassCard, EmptyState, FontFileTile, etc.
```

## Tecnologia

- Flutter 3.x / Dart 3.9+.
- Pacotes: `provider`, `file_picker`, `path_provider`, `path`, `shared_preferences`, `intl`, `brotli_fast`.

Dependências nativas (via plugins oficiais/comunidade, apenas para I/O e UI):

- `file_picker` — seletor de arquivos/pastas do sistema.
- `path_provider` — diretórios do app.
- `shared_preferences` — preferências locais.

Nenhum plugin é usado para conversão de fontes.

## Motor de conversão (Etapa 6 — implementado)

Implementado em Dart puro, sem bibliotecas nativas para processamento:

- Parser/serializador SFNT (TTF/OTF): lê e reconstrói tabelas, recalcula checksums e
  `checkSumAdjustment`.
- WOFF1 real: decodifica (zlib) para TTF/OTF e codifica TTF/OTF para WOFF preservando tabelas.
- TTF → OTF real: converte contornos TrueType (quadráticos) para CFF (cúbicos),
  reconstrói `CFF `, `hmtx`/`maxp` e remove hinting/variáveis com aviso explícito.
- OTF (CFF) → TTF real: lê CFF 1.0 (incluindo subrotinas, CID/FDSelect e flex),
  aproxima curvas cúbicas por quadráticas e reconstrói `glyf`/`loca`/`maxp`.
- WOFF2 real: codifica TTF/OTF com Brotli e transformação nula de `glyf`/`loca`.
- Validação: assinatura, limites, tabelas obrigatórias, glifos, `unitsPerEm` e contornos.
- Self-check: `dart --packages=.dart_tool/package_config.json tool/engine_check.dart`
  (validado com Roboto/Cupertino TTF, MaterialIcons OTF e fontes CFF com subrotinas).

Capacidade atual (real):

- TTF → WOFF ✅
- OTF → WOFF ✅
- WOFF → TTF (quando o conteúdo é TrueType) ✅
- WOFF → OTF (quando o conteúdo é CFF) ✅
- TTF → OTF (CFF real; hinting e variações removidos) ✅
- OTF (CFF) → TTF (cúbicas aproximadas por quadráticas; hinting CFF removido) ✅
- TTF/OTF → WOFF2 (Brotli, transformação nula) ✅
- CFF2 variável → TTF: ⛔ local; ✅ fallback online
- Leitura de WOFF2: ⛔ local; ✅ fallback online

Combinações pendentes **não são simuladas**: o motor retorna explicitamente “não suportado”.

## Fallback online (opcional)

- Ativado em **Ajustes → Conversão → Fallback online**; desativado por padrão.
- O motor local é sempre tentado primeiro. A fonte só é enviada ao fontconverter.org
  quando a conversão local não é concluída.
- Requer internet e aceita arquivos de até 15 MB. O site aplica a própria política de
  privacidade; não use para fontes confidenciais.
- Implementação testada por `tool/online_check.dart` (servidor local, sem rede externa);
  `tool/online_live_check.dart` faz um teste manual contra o site.

## Limitações técnicas conhecidas (motor local)

A conversão 100% Dart é o maior desafio do projeto:

- **Leitura de WOFF2** exige descompressão **Brotli** e reverter as transformações do
  formato; a escrita já funciona com Brotli e transformação nula.
- **OTF (CFF) → TTF** aproxima cúbicas por quadráticas (tolerância subpixel) e
  remove hinting CFF/`VORG`; glifos compostos via `seac` e **CFF2 variável** ainda
  não são suportados. As coordenadas CFF são tratadas como unidades da fonte,
  assumindo `FontMatrix` equivalente a `1/unitsPerEm` (padrão nas fontes OTF).
- Métricas, kerning, `cmap` e metadados precisam ser preservados e validados.

Essas limitações estão documentadas e são reportadas ao usuário — nunca com resultados
simulados.

## Releases, assinatura e atualização

- Cada versão é publicada por **tag** `vX.Y.Z`; o CI gera `FontLab_v<versao>.apk` e anexa ao Release.
- O CI valida `dart analyze`, `tool/engine_check.dart` e `tool/online_check.dart` em pushes
  na `main`, pull requests, tags e execução manual; o build do APK só roda em tags/manual e
  depende dessa validação.
- Para instalar por cima da versão anterior, todas as builds usam a **mesma keystore** e o
  `versionCode` deve sempre aumentar em `pubspec.yaml` (ex.: `version: 1.0.1+2`).
- Secrets obrigatórios no repositório: `KEYSTORE_BASE64`, `KEY_STORE_PASSWORD`,
  `KEY_PASSWORD`, `KEY_ALIAS`. Sem eles o build falha de propósito para nunca publicar
  um APK sem assinatura estável.

```bash
git tag v1.0.0
git push origin v1.0.0
```

## Desenvolvimento

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Checks sem Flutter (rodam no CI):

```bash
dart --packages=.dart_tool/package_config.json tool/engine_check.dart
dart --packages=.dart_tool/package_config.json tool/online_check.dart
```

Teste manual contra o site (envia uma fonte real; use com consciência):

```bash
dart --packages=.dart_tool/package_config.json tool/online_live_check.dart \
  caminho/para/fonte.woff2 ttf
```
