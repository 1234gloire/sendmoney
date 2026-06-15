import 'package:flutter/material.dart';

/// Identité visuelle dédiée aux transferts internationaux (remittance).
/// Bleu nuit / indigo profond : distinct du bleu Wave vif du wallet domestique,
/// pour donner un ton premium et "international" (type Wise / TapTap).
class RemitColors {
  // Accent principal — indigo nuit
  static const Color accent = Color(0xFF2A2F6B);
  static const Color accentDeep = Color(0xFF1A1E4A);
  static const Color accentLight = Color(0xFF4A52A8);
  static const Color accentSoft = Color(0xFFEDEEF7); // fonds très clairs

  // Dégradé du bandeau / hero
  static const Color gradientStart = Color(0xFF2A2F6B);
  static const Color gradientEnd = Color(0xFF14173A);

  static const Color background = Color(0xFFF7F8FC);
  static const Color surface = Color(0xFFFFFFFF);

  static const Color textPrimary = Color(0xFF14173A);
  static const Color textSecondary = Color(0xFF6E7191);
  static const Color textHint = Color(0xFFA0A3BD);
  static const Color textOnAccent = Color(0xFFFFFFFF);

  static const Color border = Color(0xFFE3E5F0);
  static const Color divider = Color(0xFFEDEEF5);

  static const Color success = Color(0xFF12B76A);
  static const Color error = Color(0xFFE53935);
  static const Color warning = Color(0xFFF79009);
}

/// Espacements / rayons communs au parcours remittance.
class RemitStyle {
  static const double radius = 18;
  static const double radiusLg = 24;
  static const EdgeInsets screenPadding = EdgeInsets.all(20);

  static BorderRadius get br => BorderRadius.circular(radius);
  static BorderRadius get brLg => BorderRadius.circular(radiusLg);

  static List<BoxShadow> get softShadow => [
        BoxShadow(
          color: RemitColors.accent.withValues(alpha: 0.06),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];
}
