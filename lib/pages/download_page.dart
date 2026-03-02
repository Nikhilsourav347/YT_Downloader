import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/download_provider.dart';
import '../providers/settings_provider.dart';
import '../models/stream_option.dart';
import '../models/download_task.dart';
import '../utils/url_validator.dart';

class DownloadPage extends StatefulWidget {
  const DownloadPage({super.key});

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage> {
  final _urlController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DownloadProvider>();
    final sp = context.watch<SettingsProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'MyDownloader',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ─── URL Input Section ────────────────────
          Container(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.link, size: 20, color: colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Paste video URL',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Form(
                  key: _formKey,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _urlController,
                          validator: UrlValidator.validate,
                          decoration: InputDecoration(
                            hintText: 'https://youtu.be/...',
                            filled: true,
                            fillColor: colorScheme.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            suffixIcon: _urlController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 20),
                                    onPressed: () {
                                      _urlController.clear();
                                      dp.clearMessages();
                                      setState(() {});
                                    },
                                  )
                                : null,
                          ),
                          keyboardType: TextInputType.url,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: dp.isFetchingInfo
                              ? null
                              : () => _handleFetch(context, dp, sp),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                          ),
                          child: dp.isFetchingInfo
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Fetch',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ─── Error Messages ───
          if (dp.errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    color: colorScheme.onErrorContainer,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      dp.errorMessage!,
                      style: TextStyle(
                        color: colorScheme.onErrorContainer,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ─── Active Downloads ───
          if (dp.activeTasks.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.downloading, size: 20, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Active Downloads (${dp.activeTasks.length}/5)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...dp.activeTasks.map(
              (task) => _buildDownloadTaskCard(context, task, dp),
            ),
          ],

          // ─── Completed Downloads ───
          if (dp.completedTasks.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Recently Completed',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => dp.clearCompletedTasks(),
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ...dp.completedTasks.map(
              (task) => _buildCompletedCard(context, task),
            ),
          ],

          // ─── Download folder info ───
          const SizedBox(height: 24),
          Text(
            'Saves to: ${sp.downloadFolder.isEmpty ? "Loading..." : sp.downloadFolder}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ─── Handle Fetch ───

  void _handleFetch(
    BuildContext context,
    DownloadProvider dp,
    SettingsProvider sp,
  ) {
    if (!_formKey.currentState!.validate()) return;
    dp.clearMessages();
    final url = _urlController.text.trim();

    if (dp.isFacebookUrl(url)) {
      _showFacebookError(context);
      return;
    }

    if (dp.isYouTubeUrl(url)) {
      // Capture context before async operation to avoid across-async-gap usage
      final currentContext = context;
      dp.fetchVideoInfo(url).then((_) {
        if (!mounted || dp.videoInfo == null) return;
        _showQualityBottomSheet(currentContext, dp, sp);
      }).catchError((e) {
        debugPrint('[DownloadPage] Error fetching video info: $e');
        if (mounted) {
          ScaffoldMessenger.of(currentContext).showSnackBar(
            SnackBar(content: Text('Error: ${e.toString()}')),
          );
        }
      });
    } else {
      if (sp.downloadFolder.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Download folder not configured')),
        );
        return;
      }
      dp.startDirectDownload(url, sp.downloadFolder);
    }
  }

  // ─── Quality Bottom Sheet ───

  void _showQualityBottomSheet(
    BuildContext context,
    DownloadProvider dp,
    SettingsProvider sp,
  ) {
    final info = dp.videoInfo!;
    final colorScheme = Theme.of(context).colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: ListView(
                controller: scrollController,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.3,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Thumbnail + title
                  if (info.thumbnailUrl != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        info.thumbnailUrl!,
                        width: double.infinity,
                        height: 180,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          height: 100,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(
                            child: Icon(Icons.image, size: 40),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    info.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${info.author}${info.formattedDuration.isNotEmpty ? '  •  ${info.formattedDuration}' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Video qualities
                  Text(
                    'Select Quality',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...info.streamOptions
                      .where((o) => !o.isAudioOnly)
                      .map((o) => _buildQualityTile(ctx, o, dp, sp)),

                  // Audio section
                  if (info.streamOptions.any((o) => o.isAudioOnly)) ...[
                    const Divider(height: 28),
                    Text(
                      '🎵 Audio Only',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...info.streamOptions
                        .where((o) => o.isAudioOnly)
                        .map((o) => _buildQualityTile(ctx, o, dp, sp)),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildQualityTile(
    BuildContext context,
    StreamOption option,
    DownloadProvider dp,
    SettingsProvider sp,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            Navigator.of(context).pop(); // Close bottom sheet
            dp.startYouTubeDownload(option, sp.downloadFolder);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color:
                        (option.isAudioOnly
                                ? colorScheme.tertiary
                                : colorScheme.primary)
                            .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    option.isAudioOnly ? Icons.music_note : Icons.videocam,
                    size: 20,
                    color: option.isAudioOnly
                        ? colorScheme.tertiary
                        : colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.quality,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (option.isVideoOnly && option.audioStreamInfo == null)
                        Text(
                          'Video only (will convert to audio)',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: colorScheme.error,
                                fontSize: 11,
                              ),
                        ),
                    ],
                  ),
                ),
                Text(
                  option.formattedSize,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.download, size: 20, color: colorScheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Active Download Task Card ───

  Widget _buildDownloadTaskCard(
    BuildContext context,
    DownloadTask task,
    DownloadProvider dp,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail + title row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Thumbnail
                if (task.thumbnailUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      task.thumbnailUrl!,
                      width: 80,
                      height: 50,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 80,
                        height: 50,
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.image, size: 24),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 80,
                    height: 50,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.video_file, size: 24),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        task.qualityLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Progress bar (thick)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: task.progress >= 0 ? task.progress : null,
                minHeight: 8,
                backgroundColor: colorScheme.primary.withValues(alpha: 0.12),
                color: task.isPaused
                    ? colorScheme.tertiary
                    : colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),

            // Stats row: percentage, speed, ETA + buttons
            Row(
              children: [
                // ─ Percentage
                Text(
                  task.isPaused
                      ? 'Paused'
                      : task.progress >= 0
                      ? '${(task.progress * 100).toStringAsFixed(0)}%'
                      : 'Downloading...',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
                if (task.formattedSpeed.isNotEmpty && !task.isPaused) ...[
                  const SizedBox(width: 12),
                  Text(
                    task.formattedSpeed,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
                if (task.formattedEta.isNotEmpty && !task.isPaused) ...[
                  const SizedBox(width: 8),
                  Text(
                    '• ${task.formattedEta}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
                const Spacer(),
                // Pause / Resume
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton.filledTonal(
                    onPressed: () {
                      if (task.isPaused) {
                        dp.resumeTask(task.id);
                      } else {
                        dp.pauseTask(task.id);
                      }
                    },
                    icon: Icon(
                      task.isPaused ? Icons.play_arrow : Icons.pause,
                      size: 18,
                    ),
                    padding: EdgeInsets.zero,
                    tooltip: task.isPaused ? 'Resume' : 'Pause',
                  ),
                ),
                const SizedBox(width: 6),
                // Cancel
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton.outlined(
                    onPressed: () => dp.cancelTask(task.id),
                    icon: const Icon(Icons.close, size: 18, color: Colors.red),
                    padding: EdgeInsets.zero,
                    tooltip: 'Cancel',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── Completed Card ───

  Widget _buildCompletedCard(BuildContext context, DownloadTask task) {
    final colorScheme = Theme.of(context).colorScheme;
    final isError = task.errorMessage != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: isError
          ? colorScheme.errorContainer
          : colorScheme.primaryContainer,
      child: ListTile(
        leading: Icon(
          isError ? Icons.error : Icons.check_circle,
          color: isError
              ? colorScheme.onErrorContainer
              : colorScheme.onPrimaryContainer,
        ),
        title: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            color: isError
                ? colorScheme.onErrorContainer
                : colorScheme.onPrimaryContainer,
          ),
        ),
        subtitle: Text(
          isError ? task.errorMessage! : '${task.qualityLabel} • Complete',
          maxLines: 1,
          style: TextStyle(
            fontSize: 12,
            color: isError
                ? colorScheme.onErrorContainer.withValues(alpha: 0.8)
                : colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
          ),
        ),
        dense: true,
      ),
    );
  }

  // ─── Facebook Error Dialog ───

  void _showFacebookError(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, size: 48),
        title: const Text('Facebook Not Supported'),
        content: const Text(
          'Facebook video downloads are not currently supported.\n\n'
          'Supported sources:\n'
          '• YouTube URLs\n'
          '• Direct video file URLs (.mp4, .mkv, etc.)',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
