import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';

/// Stand-in body for a tab that is built in a later step.
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.title, required this.step});

  final String title;
  final int step;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          Text(title, style: text.headlineLarge),
          const SizedBox(height: 8),
          Text(
            'Coming in step $step.',
            style: text.bodyLarge?.copyWith(color: AppColors.mutedText),
          ),
        ],
      ),
    );
  }
}
