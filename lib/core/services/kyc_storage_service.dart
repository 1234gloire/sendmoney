import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

class KycStorageService {
  static const String bucketName = 'kyc-documents';
  static const int maxFileSizeBytes = 10 * 1024 * 1024;
  static const List<String> allowedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'heic',
    'heif',
    'pdf',
  ];

  static Future<String> uploadUserDocument({
    required String userId,
    required String documentType,
    required String fileName,
    required Uint8List fileBytes,
  }) async {
    if (fileBytes.isEmpty) {
      throw Exception('Le fichier selectionne est vide');
    }
    if (fileBytes.length > maxFileSizeBytes) {
      throw Exception('Le fichier depasse la limite de 10 Mo');
    }

    final extension = _normalizedExtension(fileName);
    if (!allowedExtensions.contains(extension)) {
      throw Exception(
        'Format invalide. Utilisez une photo compatible ou un PDF.',
      );
    }

    final safeName = _safeStem(fileName);
    final storagePath =
        '$userId/$documentType/${DateTime.now().millisecondsSinceEpoch}_${safeName.trim()}.$extension';

    await SupabaseService.client.storage
        .from(bucketName)
        .uploadBinary(
          storagePath,
          fileBytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _contentTypeForExtension(extension),
          ),
        );

    return storagePath;
  }

  static Future<void> deleteDocument(String storagePath) async {
    if (!_isStoragePath(storagePath)) return;
    await SupabaseService.client.storage.from(bucketName).remove([storagePath]);
  }

  static Future<String> createDocumentUrl(
    String filePath, {
    int expiresInSeconds = 60 * 10,
  }) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) {
      throw Exception('Document introuvable');
    }
    if (!_isStoragePath(trimmed)) {
      return trimmed;
    }
    return SupabaseService.client.storage
        .from(bucketName)
        .createSignedUrl(trimmed, expiresInSeconds);
  }

  static String displayNameForPath(
    String filePath, {
    String? originalFileName,
  }) {
    final preferred = originalFileName?.trim();
    if (preferred != null && preferred.isNotEmpty) {
      return preferred;
    }
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) {
      return 'Document';
    }
    final slash = trimmed.lastIndexOf('/');
    return slash >= 0 ? trimmed.substring(slash + 1) : trimmed;
  }

  static bool isExternalUrl(String filePath) {
    final value = filePath.trim().toLowerCase();
    return value.startsWith('http://') || value.startsWith('https://');
  }

  static bool _isStoragePath(String filePath) {
    final trimmed = filePath.trim();
    return trimmed.isNotEmpty && !isExternalUrl(trimmed);
  }

  static String _normalizedExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) {
      return '';
    }
    return fileName.substring(dot + 1).toLowerCase();
  }

  static String _safeStem(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final raw = (dot <= 0 ? fileName : fileName.substring(0, dot)).trim();
    final collapsed = raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final normalized = collapsed.replaceAll(RegExp(r'_+'), '_');
    return normalized.isEmpty ? 'document' : normalized;
  }

  static String _contentTypeForExtension(String extension) {
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'heic':
        return 'image/heic';
      case 'heif':
        return 'image/heif';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'application/octet-stream';
    }
  }
}
