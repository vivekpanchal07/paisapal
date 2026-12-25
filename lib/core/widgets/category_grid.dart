import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';

/// Three columns of category buttons, as on design/screens/2-sort-message.png.
/// The chosen one is Marigold; the rest are white.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.names,
    required this.selected,
    required this.onSelected,
    this.onNew,
  });

  final List<String> names;
  final String? selected;
  final ValueChanged<String> onSelected;

  /// Shows a dashed "+ New" tile at the end (design 31).
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final name in names)
              SizedBox(
                width: width,
                child: _CategoryButton(
                  name: name,
                  selected: name == selected,
                  onTap: () => onSelected(name),
                ),
              ),
            if (onNew case final add?)
              SizedBox(
                width: width,
                child: _NewButton(onTap: add),
              ),
          ],
        );
      },
    );
  }
}

class _NewButton extends StatelessWidget {
  const _NewButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    return Semantics(
      button: true,
      label: 'New category',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: Color(0xFF8F89D9), width: 2),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: const SizedBox(
            height: 64,
            child: Center(
              child: Text(
                '+ New',
                style: TextStyle(
                  fontFamily: 'Mukta',
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.marigold : AppColors.card,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Mukta',
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
