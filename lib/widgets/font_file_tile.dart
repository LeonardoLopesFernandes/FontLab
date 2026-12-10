import 'package:flutter/material.dart';

import '../core/utils/formatters.dart';
import '../data/models/font_file.dart';
import '../theme/app_palette.dart';
import 'glass_card.dart';

class FontFileTile extends StatelessWidget {
  final FontFile file;
  final VoidCallback? onRemove;

  const FontFileTile({super.key, required this.file, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final formatLabel = file.format?.label ?? 'DESCONHECIDO';
    final invalid = file.isInvalid;
    final message = file.message;

    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: palette.accent.withValues(alpha: 0.14),
            ),
            child: Icon(Icons.font_download_outlined, color: palette.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _FormatChip(label: formatLabel),
                    const SizedBox(width: 8),
                    Text(
                      formatBytes(file.sizeBytes),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textTertiary,
                      ),
                    ),
                  ],
                ),
                if (message != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: invalid ? palette.danger : palette.warning,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Icon(
            invalid ? Icons.error_outline : Icons.verified_outlined,
            color: invalid ? palette.danger : palette.success,
            size: 20,
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Remover',
              onPressed: onRemove,
              icon: Icon(
                Icons.close_rounded,
                color: palette.textTertiary,
                size: 20,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  final String label;

  const _FormatChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: palette.accent.withValues(alpha: 0.14),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: palette.accent,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
