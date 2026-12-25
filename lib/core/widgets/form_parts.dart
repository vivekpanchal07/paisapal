import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/theme.dart';

/// Back arrow and a 24 pt Baloo title, as on "Split the bill".
class BackHeader extends StatelessWidget {
  const BackHeader({super.key, required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Transform.translate(
          offset: const Offset(-10, 0),
          child: IconButton(
            tooltip: 'Back',
            onPressed: onBack,
            icon: const Icon(Icons.chevron_left, size: 32),
            color: AppColors.ink,
          ),
        ),
        Expanded(
          child: Text(title, style: baloo(24, 700).copyWith(height: 1.1)),
        ),
      ],
    );
  }
}

/// A label above a white 52 dp field, as on "Your details".
class LabelledField extends StatelessWidget {
  const LabelledField({
    super.key,
    required this.label,
    required this.controller,
    this.optional = false,
    this.hint,
    this.help,
    this.keyboardType,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.big = false,
  });

  final String label;
  final TextEditingController controller;
  final bool optional;
  final String? hint;
  final String? help;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;

  /// The 6-letter code field: large Baloo letters.
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: mukta(16, FontWeight.w600),
            children: [
              if (optional)
                TextSpan(
                  text: ' (optional)',
                  style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          textCapitalization: textCapitalization,
          style: big
              ? baloo(32, 800).copyWith(letterSpacing: 6)
              : mukta(17, FontWeight.w600),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: mukta(17, FontWeight.w600, color: AppColors.mutedText),
            filled: true,
            fillColor: AppColors.card,
            constraints: BoxConstraints(minHeight: big ? 64 : 52),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: big ? 12 : 14,
            ),
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (help != null) ...[
          const SizedBox(height: 6),
          Text(
            help!,
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
        ],
      ],
    );
  }
}

/// Digits, commas and up to two decimal places.
final amountInputFormatter = TextInputFormatter.withFunction(
  (old, next) =>
      RegExp(r'^[\d,]{0,12}(\.\d{0,2})?$').hasMatch(next.text) ? next : old,
);
