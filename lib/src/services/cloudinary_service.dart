import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import '../utils/app_exception.dart';

class UploadException extends AppException {
  const UploadException(String fileName)
      : super('Could not upload "$fileName". Check your internet and try again.');
}

class CloudinaryService {
  final CloudinaryPublic _cloudinary = CloudinaryPublic(
    dotenv.env['CLOUDINARY_CLOUD_NAME']!,
    dotenv.env['CLOUDINARY_UPLOAD_PRESET']!,
    cache: false,
  );

  /// Uploads a picked file and returns its URL. Throws [UploadException] on
  /// failure, so an order is never saved without a file the user added.
  ///
  /// On web the file must be picked with `withData: true`.
  Future<String> uploadFile({required PlatformFile file, String folder = 'assignments'}) {
    return _upload(file.name, () => kIsWeb
        ? CloudinaryFile.fromBytesData(file.bytes!, identifier: file.name, folder: folder)
        : CloudinaryFile.fromFile(file.path!, folder: folder));
  }

  /// Uploads a voice note. On web the recorder returns a browser blob URL.
  Future<String> uploadRecording({required String path, required String folder}) async {
    if (!kIsWeb) return _upload('voice note', () => CloudinaryFile.fromFile(path, folder: folder));
    final Uint8List bytes;
    try {
      bytes = await http.readBytes(Uri.parse(path));
    } catch (e) {
      debugPrint('Reading recording failed: $e');
      throw const UploadException('voice note');
    }
    return _upload('voice note',
        () => CloudinaryFile.fromBytesData(bytes, identifier: 'voice_note', folder: folder));
  }

  Future<String> _upload(String name, CloudinaryFile Function() file) async {
    try {
      return (await _cloudinary.uploadFile(file())).secureUrl;
    } catch (e) {
      debugPrint('Cloudinary upload error: $e');
      throw UploadException(name);
    }
  }
}

final cloudinaryServiceProvider = CloudinaryService();
