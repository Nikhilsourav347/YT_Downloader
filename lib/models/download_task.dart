class DownloadTask {
  String id;
  String url;
  String title;
  String? thumbnailUrl;
  String qualityLabel;
  String? filePath;
  bool isAudioOnly;
  dynamic streamInfo; 
  dynamic audioStreamInfo;
  int totalBytes;
  double progress;
  bool isPaused;
  bool isCancelled;
  bool isComplete;
  String? errorMessage;
  int notificationId;

  int downloadedBytes = 0;
  DateTime? _lastUpdateTime;
  int _lastBytes = 0;
  String speedString = '';
  String etaString = '';

  DownloadTask({
    required this.id,
    required this.url,
    required this.title,
    this.thumbnailUrl,
    required this.qualityLabel,
    required this.isAudioOnly,
    this.streamInfo,
    this.audioStreamInfo,
    required this.totalBytes,
  })  : progress = 0.0,
        isPaused = false,
        isCancelled = false,
        isComplete = false,
        notificationId = id.hashCode;

  void updateSpeed(int currentBytes) {
    downloadedBytes = currentBytes;
    final now = DateTime.now();
    if (_lastUpdateTime == null) {
      _lastUpdateTime = now;
      _lastBytes = currentBytes;
      return;
    }
    final diff = now.difference(_lastUpdateTime!);
    if (diff.inSeconds >= 1) {
      final bytesPerSec = (currentBytes - _lastBytes) / diff.inSeconds;
      speedString = '${_formatBytes(bytesPerSec.round())}/s';

      if (totalBytes > 0 && bytesPerSec > 0) {
        final remainingBytes = totalBytes - currentBytes;
        final secondsRemaining = remainingBytes / bytesPerSec;
        etaString = _formatDuration(Duration(seconds: secondsRemaining.round()));
      }

      _lastBytes = currentBytes;
      _lastUpdateTime = now;
    }
  }

  void pause() {
    isPaused = true;
  }

  void resume() {
    isPaused = false;
  }

  void cancel() {
    isCancelled = true;
  }

  Future<void> waitIfPaused() async {
    while (isPaused && !isCancelled) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  String get formattedSpeed => speedString;
  String get formattedEta => etaString;

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    if (duration.inHours > 0) {
      return '${twoDigits(duration.inHours)}:${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}';
    }
    return '${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}';
  }
}
