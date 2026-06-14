import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/kyc_storage_service.dart';
import '../../../core/services/supabase_service.dart';

class UserKycDocument {
  final String id;
  final String documentType;
  final String? documentNumber;
  final String filePath;
  final String status;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime? reviewedAt;

  const UserKycDocument({
    required this.id,
    required this.documentType,
    this.documentNumber,
    required this.filePath,
    required this.status,
    required this.metadata,
    required this.createdAt,
    this.reviewedAt,
  });

  String? get rejectionReason =>
      (metadata['rejection_reason'] as String?)?.trim().isNotEmpty == true
      ? (metadata['rejection_reason'] as String).trim()
      : null;

  String? get originalFileName =>
      (metadata['original_file_name'] as String?)?.trim().isNotEmpty == true
      ? (metadata['original_file_name'] as String).trim()
      : null;

  factory UserKycDocument.fromJson(Map<String, dynamic> json) {
    return UserKycDocument(
      id: json['id'] as String,
      documentType: json['document_type'] as String? ?? '',
      documentNumber: json['document_number'] as String?,
      filePath: json['file_path'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      metadata: (json['metadata'] as Map<String, dynamic>?) ?? {},
      createdAt: DateTime.parse(json['created_at'] as String),
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.parse(json['reviewed_at'] as String)
          : null,
    );
  }
}

class UserKycState {
  final List<UserKycDocument> documents;
  final bool isLoading;
  final bool isSubmitting;
  final String? error;
  final String? actionError;

  const UserKycState({
    this.documents = const [],
    this.isLoading = false,
    this.isSubmitting = false,
    this.error,
    this.actionError,
  });

  UserKycState copyWith({
    List<UserKycDocument>? documents,
    bool? isLoading,
    bool? isSubmitting,
    String? error,
    String? actionError,
    bool clearError = false,
    bool clearActionError = false,
  }) {
    return UserKycState(
      documents: documents ?? this.documents,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: clearError ? null : error ?? this.error,
      actionError: clearActionError ? null : actionError ?? this.actionError,
    );
  }
}

class UserKycNotifier extends StateNotifier<UserKycState> {
  UserKycNotifier() : super(const UserKycState()) {
    load();
  }

  Future<void> load() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = state.copyWith(isLoading: false, error: 'Session indisponible');
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final rows = await SupabaseService.client
          .from('kyc_documents')
          .select(
            'id, document_type, document_number, file_path, status, metadata, created_at, reviewed_at',
          )
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      final documents = (rows as List<dynamic>)
          .map((row) => UserKycDocument.fromJson(row as Map<String, dynamic>))
          .toList();

      state = state.copyWith(documents: documents, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _extractMessage(e));
    }
  }

  Future<bool> submitDocument({
    required String documentType,
    String? documentNumber,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = state.copyWith(actionError: 'Session indisponible');
      return false;
    }

    final normalizedNumber = documentNumber?.trim();
    final normalizedName = fileName.trim();
    String? uploadedPath;

    state = state.copyWith(isSubmitting: true, clearActionError: true);
    try {
      final pending = await SupabaseService.client
          .from('kyc_documents')
          .select('id')
          .eq('user_id', userId)
          .eq('document_type', documentType)
          .eq('status', 'pending')
          .maybeSingle();

      if (pending != null) {
        state = state.copyWith(
          isSubmitting: false,
          actionError:
              'Un document de ce type est deja en attente de verification',
        );
        return false;
      }

      uploadedPath = await KycStorageService.uploadUserDocument(
        userId: userId,
        documentType: documentType,
        fileName: normalizedName,
        fileBytes: fileBytes,
      );

      await SupabaseService.client.from('kyc_documents').insert({
        'user_id': userId,
        'document_type': documentType,
        'document_number': normalizedNumber == null || normalizedNumber.isEmpty
            ? null
            : normalizedNumber,
        'file_path': uploadedPath,
        'status': 'pending',
        'metadata': {'source': 'profile', 'original_file_name': normalizedName},
      });

      await load();
      state = state.copyWith(isSubmitting: false, clearActionError: true);
      return true;
    } catch (e) {
      if (uploadedPath != null) {
        try {
          await KycStorageService.deleteDocument(uploadedPath);
        } catch (_) {}
      }
      state = state.copyWith(
        isSubmitting: false,
        actionError: _extractMessage(e),
      );
      return false;
    }
  }
}

String _extractMessage(Object error) {
  final value = error.toString();
  final index = value.indexOf(': ');
  return index >= 0 ? value.substring(index + 2) : value;
}

final userKycProvider =
    StateNotifierProvider.autoDispose<UserKycNotifier, UserKycState>(
      (_) => UserKycNotifier(),
    );
