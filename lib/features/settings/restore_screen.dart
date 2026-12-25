import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/backup_providers.dart';
import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/backup.dart';

/// The Drive backup found when signing in on a fresh phone, if any.
final driveBackupProvider = FutureProvider.autoDispose<BackupInfo?>(
  (ref) => ref.watch(backupRepositoryProvider).latestOnDrive(),
);

/// Design 15: "Welcome back" on a phone with no data.
class RestoreScreen extends ConsumerStatefulWidget {
  const RestoreScreen({super.key});

  @override
  ConsumerState<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends ConsumerState<RestoreScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = await ref.read(backupRepositoryProvider).downloadFromDrive();
      await ref.read(restoreProvider)(db);
      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final info = ref.watch(driveBackupProvider).value;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 60, 20, 28),
          children: [
            Text(
              profile?.name.isNotEmpty == true
                  ? 'Welcome back, ${profile!.name}'
                  : 'Welcome back',
              style: baloo(32, 800).copyWith(height: 1.1),
            ),
            const SizedBox(height: 8),
            Text(
              'We found a backup in your Google Drive.',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 18),
            if (info != null)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'From ${shortDate(info.madeAt)}, ${clockTime(info.madeAt)}',
                      style: mukta(17, FontWeight.w700),
                    ),
                    Text(
                      'Made on ${info.device} · ${info.payments} payments',
                      style: mukta(
                        16,
                        FontWeight.w400,
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            Text(
              'Restoring puts back your bank messages, payments, categories, '
              'budgets and rules. Your groups and splits come back by '
              'themselves.',
              style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
            ),
            if (_error case final e?) ...[
              const SizedBox(height: 12),
              Text(e, style: mukta(15, FontWeight.w600, color: AppColors.rust)),
            ],
            const SizedBox(height: 28),
            PrimaryButton(
              label: _busy ? 'Restoring…' : 'Restore',
              onPressed: _busy ? null : _restore,
            ),
            const SizedBox(height: 10),
            QuietButton(
              label: 'Start fresh',
              onPressed: _busy ? null : () => context.go('/split'),
            ),
            const SizedBox(height: 8),
            Text(
              'Starting fresh keeps the backup in Drive. You can restore it '
              'later from Settings.',
              textAlign: TextAlign.center,
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}
