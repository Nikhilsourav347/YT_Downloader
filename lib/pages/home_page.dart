import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'download_page.dart';
import 'installed_page.dart';
import 'settings_page.dart';
import '../providers/settings_provider.dart';
import '../providers/download_provider.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;
  bool _initialScanDone = false;
  VoidCallback? _settingsListener;

  final List<Widget> _pages = const [
    DownloadPage(),
    InstalledPage(),
    SettingsPage(),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialScanDone) {
      _initialScanDone = true;
      // Auto-scan download folder on app start
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final sp = context.read<SettingsProvider>();
        if (sp.downloadFolder.isNotEmpty) {
          context.read<DownloadProvider>().scanDownloadFolder(
            sp.downloadFolder,
          );
        } else {
          // Wait for settings to load, then scan - only add listener once
          _settingsListener = () {
            if (mounted && sp.isLoaded && sp.downloadFolder.isNotEmpty) {
              context.read<DownloadProvider>().scanDownloadFolder(
                sp.downloadFolder,
              );
              // Remove listener after first successful scan
              sp.removeListener(_settingsListener!);
              _settingsListener = null;
            }
          };
          sp.addListener(_settingsListener!);
        }
      });
    }
  }

  @override
  void dispose() {
    // Clean up listener to prevent memory leaks
    if (_settingsListener != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          final sp = context.read<SettingsProvider>();
          sp.removeListener(_settingsListener!);
        } catch (_) {
          // Provider might have been disposed already
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        body: IndexedStack(index: _currentIndex, children: _pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) {
            setState(() {
              _currentIndex = index;
            });
            // Re-scan when switching to Files tab
            if (index == 1) {
              final sp = context.read<SettingsProvider>();
              if (sp.downloadFolder.isNotEmpty) {
                context.read<DownloadProvider>().scanDownloadFolder(
                  sp.downloadFolder,
                );
              }
            }
          },
          animationDuration: const Duration(milliseconds: 400),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.download_outlined, size: 26),
              selectedIcon: Icon(Icons.download, size: 26),
              label: 'Downloads',
            ),
            NavigationDestination(
              icon: Icon(Icons.video_library_outlined, size: 26),
              selectedIcon: Icon(Icons.video_library, size: 26),
              label: 'Files',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined, size: 26),
              selectedIcon: Icon(Icons.settings, size: 26),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
