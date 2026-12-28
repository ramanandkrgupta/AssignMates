/// Sorts order attachment URLs by type. Every attachment lands in exactly one
/// group, so none can be hidden from the people doing the work.
class Attachments {
  final List<String> documents = [];
  final List<String> images = [];
  final List<String> videos = [];
  final List<String> audio = [];

  Attachments(List<String> urls, {String? voiceNoteUrl}) {
    for (final url in {if (voiceNoteUrl != null) voiceNoteUrl, ...urls}) {
      final path = url.toLowerCase().split('?').first;
      bool ends(List<String> extensions) => extensions.any(path.endsWith);
      if (url == voiceNoteUrl || path.contains('/audio/') || ends(['.aac', '.m4a', '.mp3', '.wav', '.ogg'])) {
        audio.add(url);
      } else if (path.contains('/videos/') || ends(['.mp4', '.mov', '.avi', '.mkv', '.webm'])) {
        videos.add(url);
      } else if (path.contains('/images/') || ends(['.jpg', '.jpeg', '.png', '.webp', '.gif', '.heic'])) {
        images.add(url);
      } else {
        documents.add(url);
      }
    }
  }
}
