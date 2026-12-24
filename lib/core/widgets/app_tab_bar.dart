import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import 'tab_icons.dart';

class AppTab {
  const AppTab(this.label, this.icon);

  final String label;
  final TabIconShape icon;
}

const appTabs = [
  AppTab('Home', TabIconShape.home),
  AppTab('Sort', TabIconShape.sort),
  AppTab('Budgets', TabIconShape.budgets),
  AppTab('Split', TabIconShape.split),
];

/// Bottom tab bar from design/html/1-home.html: white, four equal columns,
/// and a Tab highlight pill behind the icon and label of the current tab.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.sortBadgeCount = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Number of messages waiting on the Sort tab. Hidden when 0.
  final int sortBadgeCount;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.card,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Row(
            children: [
              for (var i = 0; i < appTabs.length; i++)
                Expanded(
                  child: _TabButton(
                    tab: appTabs[i],
                    selected: i == currentIndex,
                    badgeCount: appTabs[i].icon == TabIconShape.sort
                        ? sortBadgeCount
                        : 0,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  final AppTab tab;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.ink : AppColors.mutedText;
    const radius = BorderRadius.all(Radius.circular(16));
    final badgeText = badgeCount > 0 ? ', $badgeCount waiting' : '';

    return Semantics(
      button: true,
      selected: selected,
      label: '${tab.label}$badgeText',
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.tabHighlight : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Badge(
                  isLabelVisible: badgeCount > 0,
                  label: Text('$badgeCount'),
                  backgroundColor: AppColors.shared,
                  textColor: AppColors.ink,
                  child: TabIcon(tab.icon, color: color),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tab.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Mukta',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
