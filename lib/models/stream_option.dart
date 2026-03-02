class StreamOption {
  final String label;
  final String quality;
  final String format;
  final int sizeBytes;
  final bool isAudioOnly;
  final bool isVideoOnly;
  final dynamic streamInfo; 
  final dynamic audioStreamInfo;

  StreamOption({
    required this.label,
    required this.quality,
    required this.format,
    required this.sizeBytes,
    required this.isAudioOnly,
    this.isVideoOnly = false,
    required this.streamInfo,
    this.audioStreamInfo,
  });

  String get formattedSize {
    if (sizeBytes <= 0) return 'approx size';
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    if (sizeBytes < 1024 * 1024 * 1024) return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}

class VideoInfo {
  final String title;
  final String author;
  final Duration duration;
  final String? thumbnailUrl;
  final List<StreamOption> streamOptions;

  VideoInfo({
    required this.title,
    required this.author,
    required this.duration,
    required this.thumbnailUrl,
    required this.streamOptions,
  });

  String get formattedDuration {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    if (duration.inHours > 0) {
      return '${twoDigits(duration.inHours)}:${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}';
    }
    return '${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}';
  }
}
