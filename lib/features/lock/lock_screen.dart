import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_lock_providers.dart';
import '../../app/colors.dart';
import '../../app/theme.dart';

/// Design 35: covers the whole app until the phone says it's the owner.
class LockScreen extends ConsumerWidget {
  const LockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(appLockProvider.select((s) => s.loaded));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: AppColors.ink,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Center(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(26)),
                    child: Image.asset(
                      'assets/icon/icon.png',
                      width: 96,
                      height: 96,
                      semanticLabel: 'PaisaPal logo',
                    ),
                  ),
                ),
                // Still reading the setting: just the logo, for a moment.
                if (loaded) ...[
                  const SizedBox(height: 22),
                  Text(
                    'PaisaPal is locked',
                    textAlign: TextAlign.center,
                    style: baloo(30, 800, color: AppColors.card),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Use your fingerprint, face or phone PIN to open it.',
                    textAlign: TextAlign.center,
                    style: mukta(
                      16,
                      FontWeight.w400,
                      color: AppColors.mutedOnInk,
                    ),
                  ),
                ],
                const Spacer(),
                if (loaded) ...[
                  FilledButton.icon(
                    onPressed: () =>
                        ref.read(appLockProvider.notifier).unlock(),
                    icon: const Icon(Icons.fingerprint, size: 26),
                    label: const Text('Unlock'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.marigold,
                      foregroundColor: AppColors.ink,
                      minimumSize: const Size(48, 56),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(18)),
                      ),
                      textStyle: mukta(18, FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Turn the lock off in Settings › Privacy.',
                    textAlign: TextAlign.center,
                    style: mukta(
                      14,
                      FontWeight.w400,
                      color: AppColors.mutedOnInk,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
