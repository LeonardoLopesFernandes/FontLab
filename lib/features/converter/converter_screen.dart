import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/converter_controller.dart';
import '../../state/destination_controller.dart';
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
    final destination = context.watch<DestinationController>();
    final files = converter.files;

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
          'Selecione arquivos e confira a validação real do formato.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: 20),
        _PickerCard(
          picking: converter.picking,
          onTap: converter.picking ? null : converter.pick,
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
        const _EngineNotice(),
        const SizedBox(height: 14),
        _DestinationCard(
          path: destination.path,
          loading: destination.loading,
          onChange: () => onNavigate(3),
        ),
      ],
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

class _EngineNotice extends StatelessWidget {
  const _EngineNotice();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, color: palette.warning, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Motor de conversão',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  'A conversão real será habilitada numa próxima atualização. '
                  'Nenhum arquivo é alterado ou simulado enquanto o motor não '
                  'estiver validado.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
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
