import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/theme.dart';

/// A coloured card with a title and a few lines of help (designs 47 and 48).
class NoteCard extends StatelessWidget {
  const NoteCard(
    this.title,
    this.text, {
    super.key,
    required this.color,
    this.action,
  });

  final String title;
  final String text;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.all(Radius.circular(20)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: mukta(17, FontWeight.w700)),
          const SizedBox(height: 4),
          Text(text, style: mukta(15, FontWeight.w400)),
          ?action,
        ],
      ),
    ),
  );
}

/// The first letter of a bank or app, in place of its logo.
class LetterTile extends StatelessWidget {
  const LetterTile(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.soft,
      borderRadius: BorderRadius.all(Radius.circular(12)),
    ),
    child: ExcludeSemantics(
      child: Text(name[0].toUpperCase(), style: mukta(18, FontWeight.w700)),
    ),
  );
}
