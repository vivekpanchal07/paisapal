import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/lock/lock_screen.dart';
import 'app_lock_providers.dart';
import 'backup_providers.dart';
import 'gmail_providers.dart';
import 'providers.dart';
import 'router.dart';
import 'shared_providers.dart';
import 'theme.dart';

class PaisaPalApp extends ConsumerWidget {
  const PaisaPalApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(otherWritersProvider);
    ref.watch(smsCatchUpProvider);
    ref.watch(gmailCatchUpProvider);
    ref.watch(budgetAlertsProvider);
    ref.watch(sharedSyncProvider);
    ref.watch(friendSyncProvider);
    ref.watch(autoBackupProvider);
    final covered = ref.watch(appLockProvider.select((s) => s.covered));
    return MaterialApp.router(
      title: 'PaisaPal',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
      // The app lock (design 35) sits over everything, screens included.
      builder: (context, child) => Stack(
        children: [
          ?child,
          if (covered) const Positioned.fill(child: LockScreen()),
        ],
      ),
    );
  }
}
