import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/backup_providers.dart';
import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/shared_repositories.dart';

/// Design 7: sign in to split. Shown on the Split tab while signed out.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
      final profile = await ref.read(profileRepositoryProvider).load();

      // A fresh phone with a backup in Drive: offer it first (design 15).
      final backup = ref.read(backupRepositoryProvider);
      if (await backup.paymentsHere() == 0) {
        final found = await backup
            .latestOnDrive(askAccess: true)
            .catchError((Object _) => null);
        if (found != null && mounted) {
          context.go('/restore');
          return;
        }
      }
      if (!mounted) return;
      // First time: ask for the name friends see and the UPI id.
      if (profile == null || profile.name.isEmpty) {
        context.go('/split/details');
      }
    } on SignInCancelled {
      // Backed out of the account picker: nothing to say.
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not sign in. Check the internet connection and try '
              'again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 36, 20, 28),
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset(
                'assets/icon/icon.png',
                width: 112,
                height: 112,
                semanticLabel: 'PaisaPal',
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Split bills with friends',
            textAlign: TextAlign.center,
            style: baloo(32, 800).copyWith(height: 1.1),
          ),
          const SizedBox(height: 8),
          Text(
            "Sign in so groups, shares and who owes whom stay in step on "
            "everyone's phone.",
            textAlign: TextAlign.center,
            style: mukta(17, FontWeight.w400),
          ),
          const SizedBox(height: 18),
          AppCard(
            child: Column(
              children: [
                _Point(
                  icon: Icons.verified_user_outlined,
                  bold: 'Only bills you split are shared.',
                  text:
                      ' Your bank messages, other payments and budgets stay '
                      'on this phone.',
                ),
                const SizedBox(height: 10),
                _Point(
                  icon: Icons.person_add_alt,
                  bold: '',
                  text:
                      'Anyone can sign up. Friends only see a group once they '
                      'join it with your code.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (_error case final e?) ...[
            Text(e, style: mukta(15, FontWeight.w600, color: AppColors.rust)),
            const SizedBox(height: 8),
          ],
          InkButton(
            label: _busy ? 'Signing in…' : 'Continue with Google',
            onPressed: _busy ? null : _signIn,
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => context.go('/home'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.indigo,
              minimumSize: const Size(48, 48),
              textStyle: mukta(16, FontWeight.w600),
            ),
            child: const Text('Not now'),
          ),
          Text(
            'You can keep using budgets and sorting without signing in.',
            textAlign: TextAlign.center,
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.bold, required this.text});

  final IconData icon;
  final String bold;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.indigo, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: bold, style: mukta(16, FontWeight.w700)),
                TextSpan(text: text, style: mukta(16, FontWeight.w400)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
