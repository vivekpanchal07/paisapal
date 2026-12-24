import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';

/// Main action: Marigold with Ink text, as "Save split" in the designs.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _AppButton(
    label: label,
    onPressed: onPressed,
    background: AppColors.marigold,
    foreground: AppColors.ink,
  );
}

/// Quiet action: Soft with Ink text, as "Remind" in the designs.
class QuietButton extends StatelessWidget {
  const QuietButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _AppButton(
    label: label,
    onPressed: onPressed,
    background: AppColors.soft,
    foreground: AppColors.ink,
  );
}

/// Main dark button: Ink with white text, as "Save as mine" in the designs.
class InkButton extends StatelessWidget {
  const InkButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _AppButton(
    label: label,
    onPressed: onPressed,
    background: AppColors.ink,
    foreground: AppColors.card,
  );
}

class _AppButton extends StatelessWidget {
  const _AppButton({
    required this.label,
    required this.onPressed,
    required this.background,
    required this.foreground,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: AppColors.line,
        disabledForegroundColor: AppColors.mutedText,
        minimumSize: const Size(48, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Mukta',
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// A white card with radius 20, the way the designs group content.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.color = AppColors.card});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
      ),
      child: Padding(padding: const EdgeInsets.all(18), child: child),
    );
  }
}
