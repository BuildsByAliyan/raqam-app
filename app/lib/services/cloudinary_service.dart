import 'dart:io';

import 'package:path_provider/path_provider.dart';

final CloudinaryService cloudinaryService = CloudinaryService();

/// Demo: photo kahin upload nahi hoti, phone ke andar hi copy hoti hai.
class CloudinaryService {
  Future<String?> uploadItemPhoto(File file) async {
    final dir = await getApplicationDocumentsDirectory();
    final ext = file.path.split('.').last;
    final copy = await file.copy(
        '${dir.path}/item_${DateTime.now().millisecondsSinceEpoch}.$ext');
    return copy.path;
  }
}

class CloudinaryNotConfiguredException implements Exception {}

class CloudinaryUploadException implements Exception {
  final String message;
  CloudinaryUploadException(this.message);
  @override
  String toString() => message;
}
