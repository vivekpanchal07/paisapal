import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';
import 'router.dart';
import 'theme.dart';

class PaisaPalApp extends ConsumerWidget {
  const PaisaPalApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(otherWritersProvider);
    ref.watch(budgetAlertsProvider);
    return MaterialApp.router(
      title: 'PaisaPal',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
