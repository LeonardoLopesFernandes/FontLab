import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/font_format.dart';
import '../../engine/conversion/conversion_result.dart';
import '../../services/conversion_service.dart';
import '../../state/conversion_controller.dart';
import '../../state/converter_controller.dart';
import '../../state/destination_controller.dart';
import '../../state/library_controller.dart';
import '../../state/online_settings_controller.dart';
import '../../theme/app_palette.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/font_file_tile.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/section_header.dart';

class ConverterScreen extends StatelessWidget {
  final ValueChanged<int> onNavigate;

  const ConverterScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final converter = context.watch<ConverterController>();
    final conversion = context.watch<ConversionController>();
    final destination = context.watch<DestinationController>();
    final files = converter.files;
    final hasValid = files.any(
      (file) => file.format != null && !file.isInvalid,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 130),
      children: [
        Text(
          'Converter fontes',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(color: palette.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Selecione arquivos, escolha o formato e converta de verdade.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: 20),
        _PickerCard(
          picking: converter.picking,
          onTap: converter.picking ? null : () => _pick(context),
        ),
        if (converter.error != null) ...[
          const SizedBox(height: 12),
          Text(
            converter.error!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.danger),
          ),
        ],
        const SizedBox(height: 22),
        if (files.isNotEmpty) ...[
          SectionHeader(
            title: 'Arquivos (${files.length})',
            trailing: TextButton(
              onPressed: converter.clear,
              child: const Text('Limpar'),
            ),
          ),
          for (final file in files) ...[
            FontFileTile(
              file: file,
              onRemove: () => converter.remove(file.path),
            ),
            const SizedBox(height: 10),
          ],
        ] else
          const GlassCard(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 30),
            child: EmptyState(
              icon: Icons.upload_file_rounded,
              title: 'Nenhum arquivo selecionado',
              message: 'Toque em "Selecionar arquivos" para começar.',
            ),
          ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Formato de saída'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final format in FontFormat.values)
              ChoiceChip(
                label: Text(format.label),
                selected: conversion.target == format,
                onSelected: conversion.converting
                    ? null
                    : (_) => conversion.setTarget(format),
              ),
          ],
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: (!hasValid || conversion.converting)
              ? null
              : () => _convert(context),
          icon: conversion.converting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.swap_horiz_rounded),
          label: Text(
            conversion.converting
                ? 'Convertendo...'
                : 'Converter para ${conversion.target.label}',
          ),
        ),
        if (conversion.converting) ...[
          const SizedBox(height: 14),
          _ConversionProgress(
            progress: conversion.progress,
            currentFile: conversion.currentFile,
            completed: conversion.completed,
            total: conversion.total,
          ),
        ],
        if (conversion.outcomes.isNotEmpty) ...[
          const SizedBox(height: 26),
          SectionHeader(
            title: 'Resultados',
            trailing: TextButton(
              onPressed: conversion.converting
                  ? null
                  : conversion.clearOutcomes,
              child: const Text('Limpar'),
            ),
          ),
          if (conversion.summary != null) ...[
            Text(
              conversion.summary!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 10),
          ],
          for (final outcome in conversion.outcomes) ...[
            _OutcomeTile(outcome: outcome),
            const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 22),
        const _CapabilityNotice(),
        const SizedBox(height: 14),
        _DestinationCard(
          path: destination.path,
          loading: destination.loading,
          onChange: () => onNavigate(3),
        ),
      ],
    );
  }

  Future<void> _pick(BuildContext context) async {
    final converter = context.read<ConverterController>();
    final messenger = ScaffoldMessenger.of(context);
    await converter.pick();
    if (converter.error != null) {
      messenger.showSnackBar(SnackBar(content: Text(converter.error!)));
    } else if (converter.files.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Nenhuma fonte válida foi selecionada.')),
      );
    }
  }

  Future<void> _convert(BuildContext context) async {
    final conversion = context.read<ConversionController>();
    final converter = context.read<ConverterController>();
    final destination = context.read<DestinationController>();
    final library = context.read<LibraryController>();
    final onlineSettings = context.read<OnlineSettingsController>();
    final messenger = ScaffoldMessenger.of(context);

    final destinationPath = destination.path;
    if (destinationPath == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Configure a pasta de destino nos Ajustes.'),
        ),
      );
      return;
    }

    await conversion.convertAll(
      files: converter.files,
      destinationDir: destinationPath,
      library: library,
      allowOnline: onlineSettings.enabled,
      requestOnlineConsent: () =>
          _requestOnlineConsent(context, onlineSettings),
    );

    final summary = conversion.summary;
    if (summary != null) {
      messenger.showSnackBar(SnackBar(content: Text(summary)));
    }
  }

  Future<bool> _requestOnlineConsent(
    BuildContext context,
    OnlineSettingsController online,
  ) async {
    if (!context.mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tentar conversão online?'),
        content: const Text(
          'A conversão local não foi concluída. O arquivo será enviado para '
          'fontconverter.org, que aplica a própria política de privacidade. '
          'Ativar o fallback online?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ativar e tentar'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await online.setEnabled(true);
      return true;
    }
    return false;
  }
}

class _ConversionProgress extends StatelessWidget {
  final double progress;
  final String? currentFile;
  final int completed;
  final int total;

  const _ConversionProgress({
    required this.progress,
    required this.currentFile,
    required this.completed,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final percent = (progress * 100).round();
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 42,
                height: 42,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 42,
                      height: 42,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3,
                        color: palette.accent,
                        backgroundColor: palette.accent.withValues(alpha: 0.15),
                      ),
                    ),
                    Text(
                      '$percent%',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Convertendo fontes',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      currentFile ?? 'Preparando...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$completed/$total',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: palette.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              color: palette.accent,
              backgroundColor: palette.accent.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerCard extends StatelessWidget {
  final bool picking;
  final VoidCallback? onTap;

  const _PickerCard({required this.picking, this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              color: palette.accent.withValues(alpha: 0.14),
            ),
            child: picking
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: palette.accent,
                    ),
                  )
                : Icon(Icons.add_rounded, color: palette.accent, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  picking ? 'Selecionando...' : 'Selecionar arquivos',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  'TTF, OTF, WOFF e WOFF2 • múltipla seleção',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
                ),
              ],
            ),
          ),
          if (!picking)
            Icon(Icons.chevron_right_rounded, color: palette.textTertiary),
        ],
      ),
    );
  }
}

class _OutcomeTile extends StatelessWidget {
  final FileConversionOutcome outcome;

  const _OutcomeTile({required this.outcome});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (icon, color) = switch (outcome.status) {
      ConversionStatus.success => (Icons.check_circle_rounded, palette.success),
      ConversionStatus.unsupported => (Icons.science_outlined, palette.warning),
      ConversionStatus.invalid => (Icons.error_outline_rounded, palette.danger),
    };
    final tileIcon = outcome.usedOnline ? Icons.cloud_done_rounded : icon;

    return GlassCard(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(tileIcon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  outcome.file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  outcome.message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    height: 1.4,
                  ),
                ),
                if (outcome.usedOnline) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Processado pelo fontconverter.org',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: palette.textTertiary,
                    ),
                  ),
                ],
                if (outcome.outputPath != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    outcome.outputPath!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: palette.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CapabilityNotice extends StatelessWidget {
  const _CapabilityNotice();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final online = context.watch<OnlineSettingsController>();
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: palette.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'O que converte de verdade hoje',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  'TTF/OTF → WOFF e WOFF → TTF/OTF (conforme o conteúdo). '
                  'TTF → OTF (CFF real) e OTF (CFF) → TTF (curvas cúbicas '
                  'aproximadas por quadráticas) também funcionam, assim como '
                  'TTF/OTF → WOFF2 (Brotli real). A leitura de WOFF2 e o CFF2 '
                  'variável não são suportados pelo motor local — nada é '
                  'simulado.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  online.enabled
                      ? 'Fallback online ativado: quando a conversão local não '
                            'for concluída, a fonte é enviada ao '
                            'fontconverter.org.'
                      : 'Fallback online desativado: ative em Ajustes para '
                            'converter WOFF2 e CFF2 pelo fontconverter.org.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textTertiary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DestinationCard extends StatelessWidget {
  final String? path;
  final bool loading;
  final VoidCallback onChange;

  const _DestinationCard({
    required this.path,
    required this.loading,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(Icons.folder_special_rounded, color: palette.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Local de armazenamento',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  loading ? 'Carregando...' : (path ?? 'Não configurado'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onChange, child: const Text('Alterar')),
        ],
      ),
    );
  }
}
