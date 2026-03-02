import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';

import '../models/video_item.dart';
import '../models/stream_option.dart';
import '../models/download_task.dart';
import '../services/notification_service.dart';
import '../utils/url_validator.dart';

class DownloadProvider extends ChangeNotifier {
  static const int maxParallelDownloads = 5;
  static const int maxRetries = 3;

  List<VideoItem> _downloadedVideos = [];
  final List<DownloadTask> _activeTasks = [];
  final List<DownloadTask> _completedTasks = [];

  bool _isFetchingInfo = false;
  String? _errorMessage;
  String? _successMessage;

  VideoInfo? _videoInfo;
  final _notifications = NotificationService();

  // Single persistent client for info fetching
  YoutubeExplode? _ytClient;

  List<VideoItem> get downloadedVideos => _downloadedVideos;
  List<DownloadTask> get activeTasks => List.unmodifiable(_activeTasks);
  List<DownloadTask> get completedTasks => List.unmodifiable(_completedTasks);

  bool get isFetchingInfo => _isFetchingInfo;
  bool get hasActiveDownloads => _activeTasks.isNotEmpty;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;
  VideoInfo? get videoInfo => _videoInfo;

  YoutubeExplode get _yt {
    _ytClient ??= YoutubeExplode();
    return _ytClient!;
  }

  /// Extract a clean YouTube video ID from various URL formats.
  /// Returns null if the URL doesn't point to a specific video.
  String? _extractYouTubeVideoId(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;

    final host = uri.host.toLowerCase();

    String? id;

    // Short links: https://youtu.be/VIDEO_ID
    if (host.contains('youtu.be')) {
      if (uri.pathSegments.isNotEmpty) {
        id = uri.pathSegments.last;
      }
    }

    // Standard links: https://www.youtube.com/watch?v=VIDEO_ID
    if (host.contains('youtube.com') || host.contains('youtube-nocookie.com')) {
      id = uri.queryParameters['v'];

      // Shorts / embed / live: /shorts/VIDEO_ID, /embed/VIDEO_ID, /live/VIDEO_ID
      if ((id == null || id.isEmpty) && uri.pathSegments.length >= 2) {
        final first = uri.pathSegments.first.toLowerCase();
        if (first == 'shorts' || first == 'embed' || first == 'live') {
          id = uri.pathSegments[1];
        }
      }
    }

    if (id == null || id.isEmpty) return null;

    // Basic sanity check for ID length
    if (id.length < 8 || id.length > 20) return null;

    return id;
  }

  // ─── URL Detection ───────────────────────────────────────

  bool isYouTubeUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host.contains('youtube.com') ||
        host.contains('youtu.be') ||
        host.contains('youtube-nocookie.com');
  }

  bool isFacebookUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host.contains('facebook.com') ||
        host.contains('fb.watch') ||
        host.contains('fb.com');
  }

  // ─── Duplicate Check ─────────────────────────────────────

  bool _isDuplicate(String title, String quality) {
    // Only check if same video in same quality is currently downloading
    for (final task in _activeTasks) {
      if (task.title == title &&
          task.qualityLabel == quality &&
          !task.isCancelled) {
        return true;
      }
    }
    return false;
  }

  // ─── Fetch Video Info (YouTube) ──────────────────────────

  Future<void> fetchVideoInfo(String url) async {
    _errorMessage = null;
    _successMessage = null;
    _videoInfo = null;

    if (!UrlValidator.isValidUrl(url)) {
      _errorMessage = 'Invalid URL. Please enter a valid URL.';
      notifyListeners();
      return;
    }

    if (!isYouTubeUrl(url)) {
      _videoInfo = null;
      notifyListeners();
      return;
    }

    _isFetchingInfo = true;
    notifyListeners();

    try {
      debugPrint('[MyDownloader] Fetching video info for: $url');

      // Parse and validate YouTube video ID explicitly to avoid weird fragments
      final videoId = _extractYouTubeVideoId(url);
      if (videoId == null) {
        _errorMessage =
            'Invalid YouTube URL. Please paste a direct video link like '
            '"https://www.youtube.com/watch?v=VIDEO_ID" or "https://youtu.be/VIDEO_ID".';
        _isFetchingInfo = false;
        notifyListeners();
        return;
      }

      // Quick connectivity check
      try {
        final testResponse = await http
            .get(Uri.parse('https://www.youtube.com'))
            .timeout(const Duration(seconds: 10));
        debugPrint(
          '[MyDownloader] YouTube reachable: ${testResponse.statusCode}',
        );
      } catch (netErr) {
        debugPrint('[MyDownloader] Network check failed: $netErr');
        _errorMessage = 'Cannot reach YouTube. Check your internet connection.';
        _isFetchingInfo = false;
        notifyListeners();
        return;
      }

      // Step 1: Fetch video metadata — pass raw URL, library handles parsing
      debugPrint('[MyDownloader] Step 1: Getting video metadata for ID: $videoId');
      final video = await _yt.videos
          .get(videoId)
          .timeout(
            const Duration(seconds: 60),
            onTimeout: () =>
                throw TimeoutException('Video metadata fetch timed out'),
          );
      debugPrint('[MyDownloader] Got video: ${video.title}');

      // Upcoming/live videos often don't have a proper duration/streams yet.
      if (video.duration == null) {
        _errorMessage =
            'This YouTube video is upcoming, live, or not fully processed yet '
            'and cannot be downloaded at the moment.';
        _isFetchingInfo = false;
        notifyListeners();
        return;
      }

      // Step 2: Get stream manifest using the resolved video ID
      debugPrint('[MyDownloader] Step 2: Getting stream manifest...');
      final manifest = await _yt.videos.streamsClient
          .getManifest(video.id)
          .timeout(
            const Duration(seconds: 60),
            onTimeout: () =>
                throw TimeoutException('Stream manifest fetch timed out'),
          );
      debugPrint('[MyDownloader] Got ${manifest.streams.length} streams');

      // Build stream options efficiently — single pass
      final List<StreamOption> options = _buildStreamOptions(manifest);

      if (options.isEmpty) {
        _errorMessage = 'No downloadable streams found for this video.';
        _isFetchingInfo = false;
        notifyListeners();
        return;
      }

      _videoInfo = VideoInfo(
        title: video.title,
        author: video.author,
        duration: video.duration ?? const Duration(),
        thumbnailUrl: video.thumbnails.highResUrl,
        streamOptions: options,
      );

      _isFetchingInfo = false;
      notifyListeners();
    } on TimeoutException catch (e) {
      debugPrint('[MyDownloader] TIMEOUT: ${e.message}');
      _errorMessage = '${e.message ?? "Request timed out"}. Try again.';
      _isFetchingInfo = false;
      notifyListeners();
      _ytClient?.close();
      _ytClient = null;
    } on ArgumentError catch (e) {
      debugPrint('[MyDownloader] ARG ERROR: $e');
      _errorMessage = 'Invalid YouTube URL. Please paste a full YouTube link.';
      _isFetchingInfo = false;
      notifyListeners();
    } on VideoUnavailableException catch (e) {
      debugPrint('[MyDownloader] VIDEO UNAVAILABLE: $e');
      _errorMessage = 'This video is unavailable, private, or age-restricted.';
      _isFetchingInfo = false;
      notifyListeners();
    } catch (e, stack) {
      debugPrint('[MyDownloader] FETCH ERROR: $e');
      debugPrint('[MyDownloader] Stack: $stack');
      final msg = e.toString();
      if (msg.contains('SocketException') || msg.contains('Connection')) {
        _errorMessage = 'No internet connection. Please check your network.';
      } else if (msg.contains('FormatException') || msg.contains('Invalid')) {
        _errorMessage = 'Invalid URL format. Paste the full YouTube link.';
      } else {
        _errorMessage =
            'Error: ${msg.length > 120 ? '${msg.substring(0, 120)}...' : msg}';
      }
      _isFetchingInfo = false;
      notifyListeners();
      _ytClient?.close();
      _ytClient = null;
    }
  }

  /// Build stream options from manifest.
  /// - Exposes up to 5 video options, based on nearest match to:
  ///   144p, 360p, 480p, 720p, 1080p
  /// - Also exposes up to 2 audio-only options.
  List<StreamOption> _buildStreamOptions(StreamManifest manifest) {
    final List<StreamOption> options = [];

    // Allowed "display" heights. Real stream heights are mapped to the
    // nearest of these for consistent labels.
    const allowedHeights = <int>[144, 360, 480, 720, 1080];

    int _nearestAllowed(int h) {
      int best = allowedHeights.first;
      int bestDiff = (h - best).abs();
      for (final allowed in allowedHeights.skip(1)) {
        final diff = (h - allowed).abs();
        if (diff < bestDiff) {
          bestDiff = diff;
          best = allowed;
        }
      }
      return best;
    }

    // Best overall audio stream (used when we need to merge video-only).
    final bestAudioStreams = manifest.audioOnly.toList()
      ..sort(
        (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
      );
    final bestAudio =
        bestAudioStreams.isNotEmpty ? bestAudioStreams.first : null;

    // Build lookup maps per *display* height:
    // - Prefer muxed streams (video+audio) when available
    // - Fall back to video-only + best audio if needed
    final Map<int, MuxedStreamInfo> bestMuxedByDisplay = {};
    for (final s in manifest.muxed) {
      final realHeight = s.videoResolution.height;
      if (realHeight <= 0) continue;
      final displayHeight = _nearestAllowed(realHeight);
      final existing = bestMuxedByDisplay[displayHeight];
      if (existing == null || s.size.totalBytes > existing.size.totalBytes) {
        bestMuxedByDisplay[displayHeight] = s;
      }
    }

    final Map<int, VideoOnlyStreamInfo> bestVideoOnlyByDisplay = {};
    for (final s in manifest.videoOnly) {
      final realHeight = s.videoResolution.height;
      if (realHeight <= 0) continue;
      final displayHeight = _nearestAllowed(realHeight);
      final existing = bestVideoOnlyByDisplay[displayHeight];
      if (existing == null || s.size.totalBytes > existing.size.totalBytes) {
        bestVideoOnlyByDisplay[displayHeight] = s;
      }
    }

    int videoCount = 0;
    for (final displayHeight in allowedHeights) {
      if (videoCount >= 5) break;

      final muxed = bestMuxedByDisplay[displayHeight];
      final videoOnly = bestVideoOnlyByDisplay[displayHeight];

      if (muxed == null && videoOnly == null) {
        // No stream at this approximate height.
        continue;
      }

      if (muxed != null) {
        options.add(
          StreamOption(
            label:
                '${displayHeight}p${displayHeight >= 720 ? " HD" : ""} • ${muxed.container.name}',
            quality: '${displayHeight}p',
            format: muxed.container.name,
            sizeBytes: muxed.size.totalBytes,
            isAudioOnly: false,
            streamInfo: muxed,
          ),
        );
      } else if (videoOnly != null) {
        // Video-only; pair with best audio if possible.
        String label =
            '${displayHeight}p${displayHeight >= 720 ? " HD" : ""} • mp4';
        if (bestAudio == null) {
          label = '${displayHeight}p (video only - no audio) • mp4';
        }

        options.add(
          StreamOption(
            label: label,
            quality: '${displayHeight}p',
            format: 'mp4',
            sizeBytes:
                videoOnly.size.totalBytes + (bestAudio?.size.totalBytes ?? 0),
            isAudioOnly: false,
            streamInfo: videoOnly,
            audioStreamInfo: bestAudio,
            isVideoOnly: true,
          ),
        );
      }

      videoCount++;
    }

    // Audio-only — top 2 by bitrate
    final audioStreams = manifest.audioOnly.toList()
      ..sort(
        (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
      );

    int audioCount = 0;
    for (final stream in audioStreams) {
      if (audioCount >= 2) break;
      final bitrateKbps = stream.bitrate.kiloBitsPerSecond.round();
      options.add(
        StreamOption(
          label: '🎵 MP3 ${bitrateKbps}kbps',
          quality: '${bitrateKbps}kbps',
          format: stream.container.name,
          sizeBytes: stream.size.totalBytes,
          isAudioOnly: true,
          streamInfo: stream,
        ),
      );
      audioCount++;
    }

    return options;
  }

  // ─── Start YouTube download as a task ────────────────────

  void startYouTubeDownload(StreamOption option, String downloadFolder) {
    if (_activeTasks.length >= maxParallelDownloads) {
      _errorMessage =
          'Maximum $maxParallelDownloads parallel downloads reached.\nWait for a download to finish.';
      notifyListeners();
      return;
    }

    final title = _videoInfo?.title ?? 'video';
    final qualityLabel = option.isAudioOnly
        ? 'MP3 ${option.quality}'
        : option.quality;

    if (_isDuplicate(title, qualityLabel)) {
      _errorMessage = 'This video in this quality is already downloading.';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _successMessage = null;

    final task = DownloadTask(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: '',
      title: title,
      thumbnailUrl: _videoInfo?.thumbnailUrl,
      qualityLabel: option.isAudioOnly
          ? 'MP3 ${option.quality}'
          : option.quality,
      isAudioOnly: option.isAudioOnly,
      streamInfo: option.streamInfo,
      audioStreamInfo: option.audioStreamInfo,
      totalBytes: option.sizeBytes,
    );

    _activeTasks.add(task);
    _videoInfo = null;
    notifyListeners();

    // Execute download with proper error handling
    _executeYouTubeDownload(task, option, downloadFolder).catchError((error) {
      debugPrint('[MyDownloader] Download execution error: $error');
      task.errorMessage = 'Failed to start download: ${error.toString()}';
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);
      notifyListeners();
    });
  }

  Future<void> _executeYouTubeDownload(
    DownloadTask task,
    StreamOption option,
    String downloadFolder, {
    int retryCount = 0,
  }) async {
    // Use a fresh YoutubeExplode client for the actual media bytes so that
    // required headers/cookies are handled correctly by the library.
    final yt = YoutubeExplode();

    try {
      debugPrint(
        '[MyDownloader] Starting YouTube download: ${task.title} (${option.quality})',
      );
      debugPrint('[MyDownloader] Download folder: $downloadFolder');

      final streamInfo = option.streamInfo;
      final audioStreamInfo = option.audioStreamInfo;
      final bool requiresMerge = audioStreamInfo != null;

      final streamStr = streamInfo.toString();
      debugPrint(
        '[MyDownloader] Stream info: ${streamStr.length > 50 ? streamStr.substring(0, 50) : streamStr}...',
      );
      debugPrint('[MyDownloader] Requires merge: $requiresMerge');

      final sanitizedTitle = task.title
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      final extension = option.isAudioOnly
          ? 'mp3'
          : (requiresMerge ? 'mp4' : option.format);
      final fileName = '$sanitizedTitle.${option.quality}.$extension';
      final finalFilePath = p.join(downloadFolder, fileName);

      debugPrint('[MyDownloader] Final file path: $finalFilePath');

      final dir = Directory(downloadFolder);
      if (!await dir.exists()) {
        debugPrint('[MyDownloader] Creating download directory...');
        await dir.create(recursive: true);
      }

      task.filePath = finalFilePath;

      debugPrint('[MyDownloader] Showing download notification...');
      try {
        await _notifications.showDownloadProgress(
          id: task.notificationId,
          title: task.title,
          progress: 0,
          maxProgress: 100,
        );
      } catch (notifError) {
        debugPrint(
          '[MyDownloader] Notification error (non-critical): $notifError',
        );
      }

      task.progress = 0.01;
      notifyListeners();

      debugPrint(
        '[MyDownloader] Download setup complete, starting file transfer...',
      );

      if (requiresMerge) {
        // --- 2-PART DOWNLOAD + FFmpeg MERGE ---
        task.speedString = 'Downloading streams...';
        notifyListeners();

        final videoTempPath = p.join(downloadFolder, '.tmp_v_${task.id}.mp4');
        final audioTempPath = p.join(downloadFolder, '.tmp_a_${task.id}.m4a');

        final vFile = File(videoTempPath);
        final aFile = File(audioTempPath);
        final vSink = vFile.openWrite();
        final aSink = aFile.openWrite();

        int receivedBytes = 0;
        final totalSize = task.totalBytes;

        Future<void> downloadStream(
          dynamic stream,
          IOSink sink,
          String streamType,
        ) async {
          debugPrint('[MyDownloader] Starting $streamType stream download...');
          try {
            final dataStream = yt.videos.streamsClient.get(stream);

            int streamReceivedBytes = 0;
            int chunkCount = 0;

            // Use timeout to prevent hanging forever
            await for (final chunk in dataStream.timeout(
              const Duration(seconds: 30),
              onTimeout: (sink) {
                debugPrint(
                  '[MyDownloader] $streamType stream timeout - no data for 30 seconds',
                );
                throw TimeoutException(
                  '$streamType stream timeout after $chunkCount chunks',
                );
              },
            )) {
              chunkCount++;

              if (task.isCancelled) throw Exception('Cancelled');
              await task.waitIfPaused();
              if (task.isCancelled) throw Exception('Cancelled');

              if (chunk.isEmpty) {
                debugPrint('[MyDownloader] Warning: Empty chunk received');
                continue;
              }

              try {
                sink.add(chunk);
              } catch (writeError) {
                debugPrint(
                  '[MyDownloader] $streamType write error: $writeError',
                );
                throw Exception('Failed to write $streamType: $writeError');
              }

              streamReceivedBytes += chunk.length;
              receivedBytes += chunk.length;

              if (totalSize > 0) {
                task.progress =
                    (receivedBytes / totalSize) * 0.8; // First 80% is download
              }
              task.updateSpeed(receivedBytes);

              if (totalSize > 0) {
                final pct = (task.progress * 100).round();
                if (pct % 5 == 0) {
                  try {
                    await _notifications.showDownloadProgress(
                      id: task.notificationId,
                      title: task.title,
                      progress: pct,
                      maxProgress: 100,
                    );
                  } catch (_) {
                    // Ignore notification errors
                  }
                }
              }
              notifyListeners();
            }
            debugPrint(
              '[MyDownloader] $streamType stream transfer complete ($streamReceivedBytes bytes in $chunkCount chunks)',
            );
          } catch (e) {
            debugPrint('[MyDownloader] $streamType stream error: $e');
            rethrow;
          } finally {
            await sink.close();
          }
        }

        try {
          // Download concurrently
          debugPrint(
            '[MyDownloader] Starting concurrent video and audio download...',
          );
          await Future.wait([
            downloadStream(streamInfo, vSink, 'Video'),
            downloadStream(audioStreamInfo, aSink, 'Audio'),
          ]);

          debugPrint(
            '[MyDownloader] Both streams downloaded, starting merge...',
          );
          task.speedString = 'Merging audio & video...';
          task.etaString = '';
          notifyListeners();

          await _notifications.showDownloadProgress(
            id: task.notificationId,
            title: '${task.title} (Merging)',
            progress: 85,
            maxProgress: 100,
          );

          try {
            final session = await FFmpegKit.execute(
              '-i "$videoTempPath" -i "$audioTempPath" -c:v copy -c:a aac "$finalFilePath"',
            );

            final returnCode = await session.getReturnCode();

            if (!ReturnCode.isSuccess(returnCode)) {
              // Merge failed, try alternative approach
              debugPrint(
                '[MyDownloader] FFmpeg merge failed, trying re-encoding...',
              );
              final session2 = await FFmpegKit.execute(
                '-i "$videoTempPath" -i "$audioTempPath" -c:v libx264 -preset fast -c:a aac "$finalFilePath"',
              );
              final returnCode2 = await session2.getReturnCode();

              if (!ReturnCode.isSuccess(returnCode2)) {
                try {
                  await File(finalFilePath).delete();
                } catch (_) {}
                throw Exception(
                  'FFmpeg merge failed. Streams might be incompatible.',
                );
              }
            }
          } catch (ffmpegError) {
            try {
              await vFile.delete();
            } catch (_) {}
            try {
              await aFile.delete();
            } catch (_) {}
            try {
              await File(finalFilePath).delete();
            } catch (_) {}
            rethrow;
          }

          // Cleanup temps
          try {
            await vFile.delete();
          } catch (_) {}
          try {
            await aFile.delete();
          } catch (_) {}
        } catch (e) {
          try {
            await vSink.close();
          } catch (_) {}
          try {
            await aSink.close();
          } catch (_) {}
          try {
            await vFile.delete();
          } catch (_) {}
          try {
            await aFile.delete();
          } catch (_) {}
          rethrow;
        }
      } else {
        // --- SINGLE STREAM DOWNLOAD ---
        final file = File(finalFilePath);
        final fileStream = file.openWrite();
        final totalSize = task.totalBytes;
        int receivedBytes = 0;
        int chunkCount = 0;

        debugPrint('[MyDownloader] Starting single stream download...');
        debugPrint('[MyDownloader] Total size: $totalSize bytes');
        debugPrint(
          '[MyDownloader] Stream info type: ${streamInfo.runtimeType}',
        );

        try {
          debugPrint('[MyDownloader] Getting data stream from YoutubeExplode...');
          final dataStream = yt.videos.streamsClient.get(streamInfo);

          // Use timeout to prevent hanging forever
          await for (final chunk in dataStream.timeout(
            const Duration(seconds: 30),
            onTimeout: (sink) {
              debugPrint(
                '[MyDownloader] Single stream timeout - no data for 30 seconds after $chunkCount chunks',
              );
              throw TimeoutException(
                'Stream timeout after $chunkCount chunks received ($receivedBytes bytes)',
              );
            },
          )) {
            chunkCount++;
            debugPrint(
              '[MyDownloader] Received chunk #$chunkCount of ${chunk.length} bytes',
            );

            if (task.isCancelled) {
              debugPrint('[MyDownloader] Download cancelled');
              await fileStream.close();
              try {
                await file.delete();
              } catch (_) {}
              _activeTasks.remove(task);
              await _notifications.cancelNotification(task.notificationId);
              notifyListeners();
              return;
            }

            await task.waitIfPaused();
            if (task.isCancelled) {
              debugPrint('[MyDownloader] Download cancelled (after pause)');
              await fileStream.close();
              try {
                await file.delete();
              } catch (_) {}
              _activeTasks.remove(task);
              await _notifications.cancelNotification(task.notificationId);
              notifyListeners();
              return;
            }

            if (chunk.isEmpty) {
              debugPrint('[MyDownloader] Warning: Empty chunk received');
              continue;
            }

            try {
              fileStream.add(chunk);
            } catch (writeError) {
              debugPrint('[MyDownloader] File write error: $writeError');
              await fileStream.close();
              try {
                await file.delete();
              } catch (_) {}
              throw Exception('Failed to write file: $writeError');
            }

            receivedBytes += chunk.length;

            if (totalSize > 0) {
              task.progress = receivedBytes / totalSize;
            } else {
              // If size unknown, estimate progress
              task.progress = (receivedBytes / (receivedBytes + 1000)).clamp(
                0.0,
                0.99,
              );
            }
            task.updateSpeed(receivedBytes);

            if (totalSize > 0) {
              final pct = (task.progress * 100).round();
              if (pct % 2 == 0) {
                try {
                  await _notifications.showDownloadProgress(
                    id: task.notificationId,
                    title: task.title,
                    progress: pct,
                    maxProgress: 100,
                  );
                } catch (_) {
                  // Ignore notification errors
                }
              }
            }

            notifyListeners();
          }
          debugPrint(
            '[MyDownloader] Stream transfer complete ($receivedBytes bytes in $chunkCount chunks)',
          );
        } catch (streamError) {
          debugPrint('[MyDownloader] Stream error: $streamError');
          await fileStream.close();
          try {
            await file.delete();
          } catch (_) {}
          throw Exception('Stream transfer failed: $streamError');
        }

        await fileStream.close();
      }

      task.progress = 1.0;
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);

      await _notifications.showDownloadComplete(
        id: task.notificationId,
        title: task.title,
      );

      await scanDownloadFolder(downloadFolder);
    } on RangeError catch (e, stack) {
      debugPrint('[MyDownloader] RangeError during YouTube download: $e');
      debugPrint('[MyDownloader] Stack: $stack');

      // Clean up failed download file
      if (task.filePath != null) {
        try {
          await File(task.filePath!).delete();
        } catch (_) {}
      }

      task.errorMessage =
          'Download error: This YouTube link format is not fully supported yet. '
          'Please try again with the direct video URL (for example, https://www.youtube.com/watch?v=VIDEO_ID).';
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);

      await _notifications.showDownloadFailed(
        id: task.notificationId,
        title: task.title,
      );

      notifyListeners();
    } catch (e) {
      if (retryCount < maxRetries && !task.isCancelled) {
        final delay = Duration(seconds: (retryCount + 1) * 2);
        await Future.delayed(delay);
        return _executeYouTubeDownload(
          task,
          option,
          downloadFolder,
          retryCount: retryCount + 1,
        );
      }

      // Clean up failed download file
      if (task.filePath != null) {
        try {
          await File(task.filePath!).delete();
        } catch (_) {}
      }

      task.errorMessage = 'Download error: ${e.toString()}';
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);

      await _notifications.showDownloadFailed(
        id: task.notificationId,
        title: task.title,
      );

      notifyListeners();
    } finally {
      yt.close();
    }
  }

  // ─── Start direct URL download as a task ─────────────────

  void startDirectDownload(String url, String downloadFolder) {
    if (_activeTasks.length >= maxParallelDownloads) {
      _errorMessage =
          'Maximum $maxParallelDownloads parallel downloads reached.';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _successMessage = null;

    String taskTitle = 'Download';
    try {
      final uri = Uri.parse(url);
      if (uri.pathSegments.isNotEmpty) {
        taskTitle = Uri.decodeComponent(uri.pathSegments.last);
      }
    } catch (_) {}

    if (_isDuplicate(taskTitle, 'Direct')) {
      _errorMessage = 'This file is already downloading.';
      notifyListeners();
      return;
    }

    final task = DownloadTask(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: url,
      title: taskTitle,
      qualityLabel: 'Direct',
      isAudioOnly: false,
      totalBytes: 0,
    );

    _activeTasks.add(task);
    notifyListeners();

    // Execute download with proper error handling
    _executeDirectDownload(task, url, downloadFolder).catchError((error) {
      debugPrint('[MyDownloader] Direct download execution error: $error');
      task.errorMessage = 'Failed to start download: ${error.toString()}';
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);
      notifyListeners();
    });
  }

  Future<void> _executeDirectDownload(
    DownloadTask task,
    String url,
    String downloadFolder, {
    int retryCount = 0,
  }) async {
    try {
      debugPrint('[MyDownloader] Starting direct download: ${task.title}');
      debugPrint('[MyDownloader] URL: $url');
      debugPrint('[MyDownloader] Download folder: $downloadFolder');

      final uri = Uri.parse(url.trim());
      final request = http.Request('GET', uri);

      debugPrint('[MyDownloader] Sending HTTP request...');
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw TimeoutException('Connection timed out'),
      );

      debugPrint(
        '[MyDownloader] Response status: ${streamedResponse.statusCode}',
      );

      if (streamedResponse.statusCode != 200) {
        task.errorMessage = 'Status code: ${streamedResponse.statusCode}';
        task.isComplete = true;
        _activeTasks.remove(task);
        _completedTasks.add(task);
        await _notifications.showDownloadFailed(
          id: task.notificationId,
          title: task.title,
        );
        notifyListeners();
        return;
      }

      final contentType =
          streamedResponse.headers['content-type']?.toLowerCase() ?? '';
      if (contentType.contains('text/html') ||
          contentType.contains('application/xhtml')) {
        task.errorMessage = 'URL points to a web page, not a video.';
        task.isComplete = true;
        _activeTasks.remove(task);
        _completedTasks.add(task);
        notifyListeners();
        return;
      }

      String fileName = _getFileNameFromUrl(url, streamedResponse.headers);
      task.filePath = p.join(downloadFolder, fileName);

      final dir = Directory(downloadFolder);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final file = File(task.filePath!);
      final sink = file.openWrite();

      final totalBytes = streamedResponse.contentLength ?? -1;
      int receivedBytes = 0;
      int chunkCount = 0;

      debugPrint('[MyDownloader] Direct download - Total bytes: $totalBytes');

      try {
        await _notifications.showDownloadProgress(
          id: task.notificationId,
          title: task.title,
          progress: 0,
          maxProgress: 100,
        );
      } catch (_) {
        // Ignore notification errors
      }

      debugPrint('[MyDownloader] Starting direct download stream transfer...');

      await for (final chunk in streamedResponse.stream.timeout(
        const Duration(seconds: 30),
        onTimeout: (sink) {
          debugPrint(
            '[MyDownloader] Direct stream timeout - no data for 30 seconds after $chunkCount chunks',
          );
          throw TimeoutException(
            'Direct stream timeout after $chunkCount chunks ($receivedBytes bytes)',
          );
        },
      )) {
        chunkCount++;
        if (task.isCancelled) {
          debugPrint('[MyDownloader] Direct download cancelled');
          await sink.close();
          try {
            await file.delete();
          } catch (_) {}
          _activeTasks.remove(task);
          await _notifications.cancelNotification(task.notificationId);
          notifyListeners();
          return;
        }

        await task.waitIfPaused();

        if (chunk.isEmpty) {
          debugPrint(
            '[MyDownloader] Warning: Empty direct download chunk received',
          );
          continue;
        }

        try {
          sink.add(chunk);
        } catch (writeError) {
          debugPrint('[MyDownloader] Direct download write error: $writeError');
          await sink.close();
          try {
            await file.delete();
          } catch (_) {}
          throw Exception('Failed to write file: $writeError');
        }

        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          task.progress = receivedBytes / totalBytes;
          final pct = (task.progress * 100).round();
          if (pct % 2 == 0) {
            try {
              await _notifications.showDownloadProgress(
                id: task.notificationId,
                title: task.title,
                progress: pct,
                maxProgress: 100,
              );
            } catch (_) {
              // Ignore notification errors
            }
          }
        } else {
          // If size unknown, estimate progress
          task.progress = (receivedBytes / (receivedBytes + 1000)).clamp(
            0.0,
            0.99,
          );
        }
        task.updateSpeed(receivedBytes);
        notifyListeners();
      }

      debugPrint(
        '[MyDownloader] Direct download stream transfer complete ($receivedBytes bytes in $chunkCount chunks)',
      );
      await sink.close();

      task.progress = 1.0;
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);

      try {
        await _notifications.showDownloadComplete(
          id: task.notificationId,
          title: task.title,
        );
      } catch (_) {
        // Ignore notification errors
      }

      await scanDownloadFolder(downloadFolder);
    } catch (e) {
      if (retryCount < maxRetries && !task.isCancelled) {
        final delay = Duration(seconds: (retryCount + 1) * 2);
        await Future.delayed(delay);
        return _executeDirectDownload(
          task,
          url,
          downloadFolder,
          retryCount: retryCount + 1,
        );
      }

      // Clean up failed download file
      if (task.filePath != null) {
        try {
          await File(task.filePath!).delete();
        } catch (_) {}
      }

      task.errorMessage = 'Download error: ${e.toString()}';
      task.isComplete = true;
      _activeTasks.remove(task);
      _completedTasks.add(task);
      await _notifications.showDownloadFailed(
        id: task.notificationId,
        title: task.title,
      );
      notifyListeners();
    }
  }

  // ─── Task Controls ──────────────────────────────────────

  void pauseTask(String taskId) {
    for (final task in _activeTasks) {
      if (task.id == taskId) {
        task.pause();
        break;
      }
    }
    notifyListeners();
  }

  void resumeTask(String taskId) {
    for (final task in _activeTasks) {
      if (task.id == taskId) {
        task.resume();
        break;
      }
    }
    notifyListeners();
  }

  void cancelTask(String taskId) {
    for (final task in _activeTasks) {
      if (task.id == taskId) {
        task.cancel();
        // Fire and forget - cancel notification in background
        unawaited(_notifications.cancelNotification(task.notificationId));
        break;
      }
    }
    notifyListeners();
  }

  void clearCompletedTasks() {
    _completedTasks.clear();
    notifyListeners();
  }

  // ─── Helpers ─────────────────────────────────────────────

  String _getFileNameFromUrl(String url, Map<String, String> headers) {
    final contentDisposition = headers['content-disposition'];
    if (contentDisposition != null) {
      final regex = RegExp(r'filename[^;=\n]*=(["\"]?)(.+?)\1(;|$)');
      final match = regex.firstMatch(contentDisposition);
      if (match != null && match.group(2) != null) {
        return match.group(2)!;
      }
    }

    final uri = Uri.parse(url);
    final pathSegments = uri.pathSegments;
    if (pathSegments.isNotEmpty) {
      final lastSegment = pathSegments.last;
      if (lastSegment.contains('.')) {
        return Uri.decodeComponent(lastSegment);
      }
    }

    return 'video_${DateTime.now().millisecondsSinceEpoch}.mp4';
  }

  Future<void> scanDownloadFolder(String folderPath) async {
    if (folderPath.isEmpty) return;

    final dir = Directory(folderPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
      _downloadedVideos = [];
      notifyListeners();
      return;
    }

    // Clean up old temporary files
    await _cleanupTempFiles(dir);

    final List<VideoItem> videos = [];
    final mediaExtensions = [
      '.mp4',
      '.mkv',
      '.avi',
      '.mov',
      '.wmv',
      '.flv',
      '.webm',
      '.m4v',
      '.3gp',
      '.mp3',
      '.m4a',
      '.aac',
      '.ogg',
      '.opus',
    ];

    await for (final entity in dir.list()) {
      if (entity is File) {
        final fileName = p.basename(entity.path);

        // Skip hidden files and temp files
        if (fileName.startsWith('.')) continue;
        if (fileName.contains('.tmp_')) continue;

        final ext = p.extension(entity.path).toLowerCase();
        if (mediaExtensions.contains(ext)) {
          final stat = await entity.stat();
          videos.add(
            VideoItem(
              name: fileName,
              path: entity.path,
              size: stat.size,
              dateAdded: stat.modified,
            ),
          );
        }
      }
    }

    videos.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
    _downloadedVideos = videos;
    notifyListeners();
  }

  Future<void> _cleanupTempFiles(Directory dir) async {
    try {
      await for (final entity in dir.list()) {
        if (entity is File) {
          final fileName = p.basename(entity.path);
          if (fileName.startsWith('.tmp_') ||
              fileName.endsWith('.tmp') ||
              fileName.contains('.tmp_')) {
            try {
              await entity.delete();
              debugPrint('[MyDownloader] Cleaned up temp file: $fileName');
            } catch (e) {
              debugPrint('[MyDownloader] Failed to delete temp file: $e');
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[MyDownloader] Error during temp cleanup: $e');
    }
  }

  Future<void> deleteVideo(VideoItem video, String downloadFolder) async {
    try {
      final file = File(video.path);
      if (await file.exists()) {
        await file.delete();
      }
      await scanDownloadFolder(downloadFolder);
    } catch (e) {
      _errorMessage = 'Failed to delete: ${e.toString()}';
      notifyListeners();
    }
  }

  void clearMessages() {
    _errorMessage = null;
    _successMessage = null;
    _videoInfo = null;
    notifyListeners();
  }

  @override
  void dispose() {
    // Clean up persistent YouTube client
    _ytClient?.close();
    _ytClient = null;
    super.dispose();
  }
}
