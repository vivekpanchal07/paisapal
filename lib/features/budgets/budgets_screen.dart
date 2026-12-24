import 'package:material_ui/material_ui.dart';

import '../../core/widgets/coming_soon.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoon(title: 'Budgets', step: 4);
  }
}
