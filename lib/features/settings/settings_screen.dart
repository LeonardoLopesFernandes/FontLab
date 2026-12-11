import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_info.dart';
import '../../state/destination_controller.dart';
import '../../state/library_controller.dart';
import '../../state/online_settings_controller.dart';
import '../../theme/app_palette.dart';
import '../../theme/theme_controller.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/section_header.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = context.watch<ThemeController>();
    final destination = context.watch<DestinationController>();
    final library = context.watch<LibraryController>();
    final online = context.watch<OnlineSettingsController>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 130),
      children: [
        Text(
          'Ajustes',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(color: palette.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Personalize a aparência, o armazenamento e a conversão.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Aparência'),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tema',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('AMOLED')),
                  ],
                  selected: {theme.mode},
                  onSelectionChanged: (selection) =>
                      theme.setMode(selection.first),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Armazenamento'),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.folder_special_rounded,
                    color: palette.accent,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Local de armazenamento',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                destination.loading
                    ? 'Carregando...'
                    : (destination.path ?? 'Não configurado'),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.textTertiary),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => _chooseFolder(context, destination),
                      child: const Text('Alterar pasta'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _resetFolder(context, destination),
                      child: const Text('Restaurar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Conversão'),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_outlined, color: palette.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Fallback online',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: online.enabled,
                    onChanged: (value) => _toggleOnline(context, online, value),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Tenta a conversão local primeiro. Se ela não for concluída, '
                'envia a fonte para fontconverter.org (sujeito à política de '
                'privacidade do site).',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textTertiary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                online.enabled
                    ? 'Ativado: requer internet e aceita até 15 MB por arquivo.'
                    : 'Desativado: nenhum arquivo sai do dispositivo.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: online.enabled ? palette.accent : palette.textTertiary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Dados'),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(
                Icons.cleaning_services_rounded,
                color: palette.danger,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Limpar histórico',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${library.count} registro(s) salvos',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: library.isEmpty
                    ? null
                    : () => _clearHistory(context, library),
                child: Text('Limpar', style: TextStyle(color: palette.danger)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Sobre'),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [palette.accent, palette.accentSecondary],
                  ),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'F',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${AppInfo.name} ${AppInfo.version}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppInfo.description,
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
        ),
      ],
    );
  }

  Future<void> _toggleOnline(
    BuildContext context,
    OnlineSettingsController online,
    bool value,
  ) async {
    if (!value) {
      await online.setEnabled(false);
      return;
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ativar fallback online?'),
        content: const Text(
          'A conversão local continua sendo tentada primeiro. Quando ela não '
          'suportar o formato, a fonte será enviada para fontconverter.org. '
          'Não envie fontes confidenciais. O site aplica a própria política '
          'de privacidade (fontconverter.org/privacy).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ativar'),
          ),
        ],
      ),
    );

    if (accepted == true) {
      await online.setEnabled(true);
    }
  }

  Future<void> _chooseFolder(
    BuildContext context,
    DestinationController destination,
  ) async {
    final selected = await FilePicker.platform.getDirectoryPath();
    if (selected == null || selected.isEmpty) return;
    await destination.set(selected);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pasta de destino atualizada.')),
    );
  }

  Future<void> _resetFolder(
    BuildContext context,
    DestinationController destination,
  ) async {
    await destination.reset();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Pasta padrão restaurada.')));
  }

  Future<void> _clearHistory(
    BuildContext context,
    LibraryController library,
  ) async {
    final palette = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.surfaceStrong,
        title: Text(
          'Limpar histórico?',
          style: TextStyle(color: palette.textPrimary),
        ),
        content: Text(
          'Todos os registros de conversão serão removidos. '
          'Os arquivos convertidos não são apagados.',
          style: TextStyle(color: palette.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Limpar', style: TextStyle(color: palette.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await library.clear();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Histórico limpo.')));
  }
}
