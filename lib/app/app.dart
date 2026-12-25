import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_providers.dart';
import 'providers.dart';
import 'router.dart';
import 'shared_providers.dart';
import 'theme.dart';

class PaisaPalApp extends ConsumerWidget {
  const PaisaPalApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(otherWritersProvider);
    ref.watch(budgetAlertsProvider);
    ref.watch(sharedSyncProvider);
    ref.watch(autoBackupProvider);
    return MaterialApp.router(
      title: 'PaisaPal',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
