import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/theme_provider.dart';
import '../providers/settings_provider.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final settingsProvider = context.watch<SettingsProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ─── Theme Settings ───
          _SectionHeader(icon: Icons.palette_outlined, title: 'Appearance'),
          Card(
            child: Column(
              children: [
                _buildThemeTile(
                  context,
                  icon: Icons.dark_mode,
                  title: 'Dark Mode',
                  subtitle: 'AMOLED dark theme',
                  value: ThemeMode.dark,
                  groupValue: themeProvider.themeMode,
                  onChanged: (mode) => themeProvider.setThemeMode(mode),
                ),
                const Divider(height: 1, indent: 56, endIndent: 16),
                _buildThemeTile(
                  context,
                  icon: Icons.light_mode,
                  title: 'Light Mode',
                  subtitle: 'Clean light theme',
                  value: ThemeMode.light,
                  groupValue: themeProvider.themeMode,
                  onChanged: (mode) => themeProvider.setThemeMode(mode),
                ),
                const Divider(height: 1, indent: 56, endIndent: 16),
                _buildThemeTile(
                  context,
                  icon: Icons.settings_suggest,
                  title: 'System Default',
                  subtitle: 'Follow system settings',
                  value: ThemeMode.system,
                  groupValue: themeProvider.themeMode,
                  onChanged: (mode) => themeProvider.setThemeMode(mode),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ─── Download Folder ───
          _SectionHeader(
              icon: Icons.folder_outlined, title: 'Download Location'),
          Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.folder, color: colorScheme.primary, size: 22),
              ),
              title: const Text('Download Folder',
                  style: TextStyle(fontWeight: FontWeight.w500)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  settingsProvider.downloadFolder.isEmpty
                      ? 'Loading...'
                      : settingsProvider.downloadFolder,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: colorScheme.primary, fontSize: 12),
                ),
              ),
              trailing: FilledButton.tonal(
                onPressed: () =>
                    _pickFolder(context, settingsProvider),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Change'),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // ─── Storage ───
          _SectionHeader(icon: Icons.storage_outlined, title: 'Storage'),
          Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child:
                    Icon(Icons.cleaning_services, color: colorScheme.error, size: 22),
              ),
              title: const Text('Clear Cache',
                  style: TextStyle(fontWeight: FontWeight.w500)),
              subtitle: const Text('Free up temporary storage',
                  style: TextStyle(fontSize: 12)),
              trailing: FilledButton.tonal(
                onPressed: () => _confirmClearCache(context, settingsProvider),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Clear'),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // ─── About ───
          _SectionHeader(icon: Icons.info_outlined, title: 'About'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.download,
                        color: colorScheme.primary, size: 22),
                  ),
                  title: const Text('MyDownloader',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Version 1.1.0'),
                ),
                const Divider(height: 1, indent: 56, endIndent: 16),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.tertiaryContainer
                          .withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline,
                            color: colorScheme.onTertiaryContainer, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'For educational purposes only. '
                            'Users must comply with platform terms of service.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: colorScheme.onTertiaryContainer,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildThemeTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required ThemeMode value,
    required ThemeMode groupValue,
    required ValueChanged<ThemeMode> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isSelected = value == groupValue;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: (isSelected ? colorScheme.primary : colorScheme.onSurface)
              .withValues(alpha: isSelected ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon,
            color: isSelected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
            size: 22),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: Radio<ThemeMode>(
        value: value,
        groupValue: groupValue,
        onChanged: (v) => onChanged(v!),
      ),
      onTap: () => onChanged(value),
    );
  }

  Future<void> _pickFolder(
      BuildContext context, SettingsProvider settingsProvider) async {
    final result = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select Download Folder',
    );
    if (result != null) {
      settingsProvider.setDownloadFolder(result);
    }
  }

  void _confirmClearCache(
      BuildContext context, SettingsProvider settingsProvider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear Cache'),
        content: const Text(
            'This will delete temporary files used by the app. '
            'Your downloaded videos will not be affected.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              settingsProvider.clearCache();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Cache cleared successfully'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
