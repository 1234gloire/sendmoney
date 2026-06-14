import 'package:intl/intl.dart';
import '../constants/app_constants.dart';

class CurrencyFormatter {
  static final _formatter = NumberFormat('#,###', 'fr_FR');

  static String format(double amount) {
    return '${_formatter.format(amount.toInt())} ${AppConstants.currencySymbol}';
  }

  static String formatCompact(double amount) {
    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(1)}M ${AppConstants.currencySymbol}';
    } else if (amount >= 1000) {
      return '${(amount / 1000).toStringAsFixed(0)}K ${AppConstants.currencySymbol}';
    }
    return format(amount);
  }
}

class DateFormatter {
  static DateFormat _buildFormat(String pattern, [String? locale]) {
    try {
      return DateFormat(pattern, locale);
    } catch (_) {
      return DateFormat(pattern);
    }
  }

  static String formatDate(DateTime date) {
    return _buildFormat('dd/MM/yyyy', 'fr_FR').format(date);
  }

  static String formatDateTime(DateTime date) {
    return _buildFormat('dd/MM/yyyy à HH:mm', 'fr_FR').format(date);
  }

  static String formatRelative(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inHours < 1) return 'Il y a ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'Il y a ${diff.inHours}h';
    if (diff.inDays == 1) return 'Hier';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} jours';
    return formatDate(date);
  }

  static String formatTime(DateTime date) {
    return _buildFormat('HH:mm').format(date);
  }
}

class Validators {
  static String? phone(String? value) {
    if (value == null || value.isEmpty) return 'Le numéro est requis';
    final cleaned = value.replaceAll(' ', '');
    if (cleaned.length < 9) return 'Numéro invalide';
    if (!RegExp(r'^[0-9+]+$').hasMatch(cleaned)) return 'Numéro invalide';
    return null;
  }

  static String? required(String? value, [String? fieldName]) {
    if (value == null || value.trim().isEmpty) {
      return '${fieldName ?? 'Ce champ'} est requis';
    }
    return null;
  }

  static String? amount(String? value, {double? min, double? max}) {
    if (value == null || value.isEmpty) return 'Le montant est requis';
    final amount = double.tryParse(value.replaceAll(' ', ''));
    if (amount == null) return 'Montant invalide';
    if (amount <= 0) return 'Le montant doit être supérieur à 0';
    if (min != null && amount < min) {
      return 'Montant minimum : ${min.toInt()} XAF';
    }
    if (max != null && amount > max) {
      return 'Montant maximum : ${max.toInt()} XAF';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.isEmpty) return "L'email est requis";
    final emailRegex = RegExp(r'^[\w\.\+\-]+@[\w\-]+\.[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(value.trim())) return 'Email invalide';
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Le mot de passe est requis';
    if (value.length < 6) return 'Minimum 6 caractères';
    return null;
  }
}
