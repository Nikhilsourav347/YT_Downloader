import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() async {
  final yt = YoutubeExplode();
  final url = 'https://youtu.be/dQw4w9WgXcQ?si=_TuLWmWKP0AdZWF'; // example
  try {
    print('Testing yt-explode...');
    final video = await yt.videos.get(url);
    print('Title: ${video.title}');
    final manifest = await yt.videos.streamsClient.getManifest(url);
    print('Streams: ${manifest.muxed.length}');
  } catch (e) {
    print('Error: $e');
  } finally {
    yt.close();
  }
}
