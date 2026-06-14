import 'package:flutter/material.dart';

import '../theme/remittance_theme.dart';

/// Bouton principal du parcours remittance (indigo nuit).
class RemitButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool isOutlined;
  final IconData? icon;

  const RemitButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isLoading = false,
    this.isOutlined = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final child = isLoading
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: Colors.white),
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
              Text(label,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ],
          );

    if (isOutlined) {
      return SizedBox(
        height: 54,
        width: double.infinity,
        child: OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: RemitColors.accent,
            side: const BorderSide(color: RemitColors.accent, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: RemitStyle.br),
          ),
          child: child,
        ),
      );
    }
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: RemitColors.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: RemitColors.accent.withValues(alpha: 0.4),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: RemitStyle.br),
        ),
        child: child,
      ),
    );
  }
}

/// Bandeau de sens : "🇸🇳 Sénégal → 🇨🇬 Congo".
class RemitCorridorPill extends StatelessWidget {
  final String fromLabel;
  final String toLabel;

  const RemitCorridorPill({
    super.key,
    required this.fromLabel,
    required this.toLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [RemitColors.gradientStart, RemitColors.gradientEnd],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: RemitStyle.brLg,
        boxShadow: RemitStyle.softShadow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              fromLabel,
              textAlign: TextAlign.right,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Icon(Icons.arrow_forward_rounded,
                color: Colors.white, size: 20),
          ),
          Flexible(
            child: Text(
              toLabel,
              textAlign: TextAlign.left,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte de saisie de montant "héros" (gros chiffre + devise).
class RemitAmountField extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final String currency;
  final bool readOnly;
  final String? readOnlyValue;
  final ValueChanged<String>? onChanged;

  const RemitAmountField({
    super.key,
    required this.label,
    required this.currency,
    this.controller,
    this.readOnly = false,
    this.readOnlyValue,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: readOnly ? RemitColors.accentSoft : RemitColors.surface,
        borderRadius: RemitStyle.br,
        border: Border.all(
          color: readOnly ? Colors.transparent : RemitColors.border,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: RemitColors.textSecondary,
                letterSpacing: 0.5),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: readOnly
                    ? Text(
                        readOnlyValue ?? '0',
                        style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: RemitColors.accent),
                      )
                    : TextField(
                        controller: controller,
                        onChanged: onChanged,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: RemitColors.textPrimary),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: '0',
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: RemitColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  currency,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: RemitColors.accent),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ligne récap clé/valeur (frais, total, taux...).
class RemitInfoLine extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;

  const RemitInfoLine(this.label, this.value, {super.key, this.strong = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 13.5, color: RemitColors.textSecondary)),
          Text(
            value,
            style: TextStyle(
              fontSize: strong ? 15 : 13.5,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              color: RemitColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
