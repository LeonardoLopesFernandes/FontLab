# FontLab

Conversor e gerenciador de fontes tipográficas para Android, feito em Flutter/Dart, com
processamento local e offline.

## Status do desenvolvimento

- Etapas 1–5 concluídas: estrutura, sistema visual, dashboard, navegação e seleção/validação de arquivos.
- Etapas 6–10 pendentes: motor real de conversão, gerenciamento, pasta de destino completa,
  histórico e visualizador de fontes.

> Importante: **nenhuma conversão é simulada**. Enquanto o motor real não estiver
> implementado e validado, o app apenas seleciona, detecta e valida arquivos.

## O que já funciona

- Dashboard com atalhos, contadores reais e área de recentes.
- Navegação por abas (Início, Converter, Biblioteca, Ajustes).
- Seleção múltipla de arquivos de fonte (`.ttf`, `.otf`, `.woff`, `.woff2`).
- Detecção de formato pela assinatura binária (magic bytes), não pela extensão.
- Validação básica de integridade e aviso quando a extensão diverge do conteúdo.
- Tema claro/escuro/automático (persistido).
- Pasta de destino configurável, com valor padrão `FontLab/Converted Fonts`.
- Histórico persistido (vazio até o motor de conversão existir).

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
    settings/         Tema, armazenamento, dados, sobre
  services/           StorageService, FontFileService
  state/              Theme, Converter, Library, Destination controllers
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

## Motor de conversão (Etapa 6 — em andamento)

Implementado em Dart puro, sem bibliotecas nativas para processamento:

- Parser/serializador SFNT (TTF/OTF): lê e reconstrói tabelas, recalcula checksums e
  `checkSumAdjustment`.
- WOFF1 real: decodifica (zlib) para TTF/OTF e codifica TTF/OTF para WOFF preservando tabelas.
- TTF → OTF real: converte contornos TrueType (quadráticos) para CFF (cúbicos),
  reconstrói `CFF `, `hmtx`/`maxp` e remove hinting/variáveis com aviso explícito.
- WOFF2 real: codifica TTF/OTF com Brotli e transformação nula de `glyf`/`loca`.
- Validação: assinatura, limites, tabelas obrigatórias, glifos, `unitsPerEm` e contornos.
- Self-check: `dart --packages=.dart_tool/package_config.json tool/engine_check.dart`
  (validado com Roboto/Cupertino TTF e MaterialIcons OTF).

Capacidade atual (real):

- TTF → WOFF ✅
- OTF → WOFF ✅
- WOFF → TTF (quando o conteúdo é TrueType) ✅
- WOFF → OTF (quando o conteúdo é CFF) ✅
- TTF → OTF (CFF real; hinting e variações removidos) ✅
- TTF/OTF → WOFF2 (Brotli, transformação nula) ✅
- OTF (CFF) → TTF ⛔ pendente
- Leitura de WOFF2 ⛔ pendente

Combinações pendentes **não são simuladas**: o motor retorna explicitamente “não suportado”.

## Limitações técnicas conhecidas (motor de conversão)

A conversão 100% Dart é o maior desafio do projeto:

- **Leitura de WOFF2** exige descompressão **Brotli** e reverter as transformações do
  formato; a escrita já funciona com Brotli e transformação nula.
- **OTF (CFF) → TTF** exige reinterpretar contornos cúbicos como quadráticos; o
  caminho inverso (TTF → CFF) já é real.
- Métricas, kerning, `cmap` e metadados precisam ser preservados e validados.

Essas limitações serão tratadas nas etapas 6–10 e documentadas conforme forem
implementadas — nunca com resultados simulados.

## Releases, assinatura e atualização

- Cada versão é publicada por **tag** `vX.Y.Z`; o CI gera `FontLab_v<versao>.apk` e anexa ao Release.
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
