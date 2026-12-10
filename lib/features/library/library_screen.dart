import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/conversion_record.dart';
import '../../state/library_controller.dart';
import '../../theme/app_palette.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/glass_card.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final library = context.watch<LibraryController>();
    final records = library.records;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 130),
      children: [
        Text(
          'Biblioteca',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(color: palette.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Histórico real das conversões concluídas.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: 20),
        if (records.isEmpty)
          const GlassCard(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 30),
            child: EmptyState(
              icon: Icons.collections_bookmark_rounded,
              title: 'Nenhuma conversão ainda',
              message: 'As conversões concluídas aparecerão aqui.',
            ),
          )
        else
          for (final record in records) ...[
            _RecordTile(
              record: record,
              onDelete: () => _confirmDelete(context, library, record),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    LibraryController library,
    ConversionRecord record,
  ) async {
    final palette = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.surfaceStrong,
        title: Text(
          'Remover do histórico?',
          style: TextStyle(color: palette.textPrimary),
        ),
        content: Text(
          'O registro de "${record.sourceName}" será removido do histórico. '
          'O arquivo convertido no armazenamento não é apagado.',
          style: TextStyle(color: palette.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Remover', style: TextStyle(color: palette.danger)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await library.remove(record.id);
    }
  }
}

class _RecordTile extends StatelessWidget {
  final ConversionRecord record;
  final VoidCallback onDelete;

  const _RecordTile({required this.record, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: palette.accent.withValues(alpha: 0.14),
            ),
            child: Icon(
              Icons.text_fields_rounded,
              color: palette.accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.sourceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  '${record.sourceFormat.label} → ${record.targetFormat.label} • '
                  '${formatBytes(record.sizeBytes)}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  formatDateTime(record.createdAt),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remover do histórico',
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              color: palette.textTertiary,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}
