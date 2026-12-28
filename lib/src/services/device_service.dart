import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/writer_application_model.dart';

final deviceServiceProvider = Provider((ref) => const DeviceService());

/// Describes this phone for a writer application. MainActivity.kt answers on
/// Android; elsewhere the ID is random and lasts until the app is removed.
class DeviceService {
  static const _channel = MethodChannel('assignmates/device');

  const DeviceService();

  Future<DeviceInfo> read() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final info = await _channel.invokeMapMethod<String, dynamic>('info');
      if (info != null) return DeviceInfo.fromMap(info);
    }
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('installId');
    if (id == null) {
      final random = Random.secure();
      id = List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join();
      await prefs.setString('installId', id);
    }
    return DeviceInfo(id: id, model: kIsWeb ? 'Web browser' : 'Not Android', os: defaultTargetPlatform.name);
  }
}
