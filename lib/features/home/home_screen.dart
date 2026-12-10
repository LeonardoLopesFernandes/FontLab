import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_info.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/conversion_record.dart';
import '../../state/converter_controller.dart';
import '../../state/library_controller.dart';
import '../../theme/app_palette.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/section_header.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onNavigate;

  const HomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final converter = context.watch<ConverterController>();
    final library = context.watch<LibraryController>();
    final recents = library.records.take(3).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 130),
      children: [
        _Header(onSettings: () => onNavigate(3)),
        const SizedBox(height: 24),
        _HeroCard(onConvert: () => onNavigate(1)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.verified_rounded,
                value: '${library.count}',
                label: 'Convertidas',
                color: palette.success,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _StatCard(
                icon: Icons.folder_open_rounded,
                value: '${converter.count}',
                label: 'Selecionadas',
                color: palette.accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        const SectionHeader(title: 'Ferramentas'),
        Row(
          children: [
            Expanded(
              child: _ToolCard(
                icon: Icons.swap_horiz_rounded,
                title: 'Converter',
                subtitle: 'Selecionar fontes',
                onTap: () => onNavigate(1),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _ToolCard(
                icon: Icons.collections_bookmark_rounded,
                title: 'Biblioteca',
                subtitle: 'Histórico real',
                onTap: () => onNavigate(2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _ToolCard(
                icon: Icons.folder_special_rounded,
                title: 'Armazenamento',
                subtitle: 'Pasta de destino',
                onTap: () => onNavigate(3),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _ToolCard(
                icon: Icons.tune_rounded,
                title: 'Ajustes',
                subtitle: 'Tema e aplicativo',
                onTap: () => onNavigate(3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        SectionHeader(
          title: 'Recentes',
          trailing: TextButton(
            onPressed: () => onNavigate(2),
            child: const Text('Ver biblioteca'),
          ),
        ),
        if (recents.isEmpty)
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: const EmptyState(
              icon: Icons.history_rounded,
              title: 'Nenhuma conversão ainda',
              message: 'Suas conversões aparecerão aqui.',
            ),
          )
        else
          for (final record in recents) ...[
            _RecentTile(record: record),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onSettings;

  const _Header({required this.onSettings});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        const _FontLabMark(),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppInfo.name,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: palette.textPrimary),
            ),
            Text(
              AppInfo.tagline,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
            ),
          ],
        ),
        const Spacer(),
        IconButton(
          tooltip: 'Configurações',
          onPressed: onSettings,
          icon: Icon(Icons.settings_rounded, color: palette.textSecondary),
        ),
      ],
    );
  }
}

class _FontLabMark extends StatelessWidget {
  const _FontLabMark();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.accent, palette.accentSecondary],
        ),
        boxShadow: [
          BoxShadow(
            color: palette.accent.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const Text(
        'F',
        style: TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final VoidCallback onConvert;

  const _HeroCard({required this.onConvert});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onConvert,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [palette.accent, palette.accentSecondary],
            ),
            boxShadow: [
              BoxShadow(
                color: palette.accent.withValues(alpha: 0.35),
                blurRadius: 28,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CONVERSÃO LOCAL',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: palette.onAccent.withValues(alpha: 0.75),
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Converter fonte',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: palette.onAccent),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'TTF • OTF • WOFF • WOFF2',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.onAccent.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            color: palette.onAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Selecionar arquivos',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: palette.onAccent),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.onAccent.withValues(alpha: 0.16),
                  ),
                  child: Icon(
                    Icons.font_download_rounded,
                    color: palette.onAccent,
                    size: 38,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: color.withValues(alpha: 0.14),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: palette.textPrimary),
              ),
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ToolCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: palette.accent.withValues(alpha: 0.14),
            ),
            child: Icon(icon, color: palette.accent, size: 22),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  final ConversionRecord record;

  const _RecentTile({required this.record});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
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
                  '${formatDateTime(record.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: palette.textTertiary),
        ],
      ),
    );
  }
}
