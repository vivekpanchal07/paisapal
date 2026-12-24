import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../core/widgets/buttons.dart';
import '../../platform/platform_bridge.dart';

/// Asks for SMS and notification permission, and explains what to do when
/// Android or the phone maker gets in the way.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  late final AppLifecycleListener _lifecycle;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    // Coming back from Settings: check again.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(permissionStateProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _allow() async {
    await ref.read(appPermissionsProvider).request();
    setState(() => _asked = true);
    ref.invalidate(permissionStateProvider);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = ref.watch(permissionStateProvider).value;
    final phone = ref.watch(phoneInfoProvider).value;
    final bridge = ref.read(platformBridgeProvider);
    final allGranted = state?.allGranted ?? false;

    // Asked, still refused: on Android 13+ this is usually "restricted
    // settings" for an app installed from a file.
    final smsBlocked =
        state != null &&
        !state.smsGranted &&
        (_asked || state.smsPermanentlyDenied);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Text('Read bank messages', style: text.headlineLarge),
            const SizedBox(height: 8),
            Text(
              'PaisaPal notices payment messages from your bank and asks which '
              'category each one belongs to. Messages are read on this phone '
              'and never uploaded.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 20),
            _PermissionCard(
              title: 'Bank messages',
              reason: 'To notice payments, even when the app is closed.',
              granted: state?.smsGranted,
            ),
            const SizedBox(height: 12),
            _PermissionCard(
              title: 'Notifications',
              reason: 'To ask which category a payment belongs to.',
              granted: state?.notificationsGranted,
            ),
            if (smsBlocked) ...[
              const SizedBox(height: 12),
              _RestrictedHelp(phone: phone, onOpen: bridge.openAppSettings),
            ],
            if (phone?.hasAutoStartScreen ?? false) ...[
              const SizedBox(height: 12),
              _PhoneSettingsCard(onOpen: bridge.openAutoStartSettings),
            ],
            const SizedBox(height: 24),
            if (allGranted)
              PrimaryButton(
                label: 'Continue',
                onPressed: () => context.go('/home'),
              )
            else ...[
              PrimaryButton(label: 'Allow', onPressed: _allow),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => context.go('/home'),
                  child: const Text('Not now'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.title,
    required this.reason,
    required this.granted,
  });

  final String title;
  final String reason;
  final bool? granted;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = switch (granted) {
      true => 'Allowed',
      false => 'Not allowed',
      null => '',
    };
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                Text(
                  reason,
                  style: text.bodyLarge?.copyWith(color: AppColors.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Words, not just colour.
          Text(
            label,
            style: text.labelLarge?.copyWith(
              color: granted == true ? AppColors.indigo : AppColors.rust,
            ),
          ),
        ],
      ),
    );
  }
}

class _RestrictedHelp extends StatelessWidget {
  const _RestrictedHelp({required this.phone, required this.onOpen});

  final PhoneInfo? phone;
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final restricted = phone?.mayRestrictSms ?? true;
    return AppCard(
      color: AppColors.soft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Allow it in Settings', style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            restricted
                ? 'Android may block this for apps installed from a file.\n'
                      '1. Open PaisaPal settings below.\n'
                      '2. Tap ⋮ at the top right, then '
                      '"Allow restricted settings".\n'
                      '3. Open Permissions, then SMS, and choose Allow.'
                : 'Open PaisaPal settings, then Permissions, then SMS, '
                      'and choose Allow.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 12),
          QuietButton(label: 'Open PaisaPal settings', onPressed: onOpen),
        ],
      ),
    );
  }
}

class _PhoneSettingsCard extends StatelessWidget {
  const _PhoneSettingsCard({required this.onOpen});

  final Future<bool> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Phone settings', style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Your phone may stop PaisaPal from starting in the background. '
            'Turn on Auto-start for PaisaPal, and set its Battery use to '
            'No restrictions.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 12),
          QuietButton(label: 'Open auto-start settings', onPressed: onOpen),
        ],
      ),
    );
  }
}
