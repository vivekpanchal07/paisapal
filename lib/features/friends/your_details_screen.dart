import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';

/// Design 8: the name friends see, and an optional UPI id.
class YourDetailsScreen extends ConsumerStatefulWidget {
  const YourDetailsScreen({super.key});

  @override
  ConsumerState<YourDetailsScreen> createState() => _YourDetailsScreenState();
}

class _YourDetailsScreenState extends ConsumerState<YourDetailsScreen> {
  final _name = TextEditingController();
  final _upi = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _upi.dispose();
    super.dispose();
  }

  bool get _upiLooksWrong {
    final u = _upi.text.trim();
    return u.isNotEmpty && !RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$').hasMatch(u);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _upiLooksWrong) return;
    setState(() => _saving = true);
    await ref
        .read(profileRepositoryProvider)
        .saveDetails(name: _name.text, upiId: _upi.text);
    ref.invalidate(profileProvider);
    if (mounted) context.go('/split');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider).value;
    if (!_loaded && (profile != null || user != null)) {
      _loaded = true;
      _name.text = profile?.name.isNotEmpty == true
          ? profile!.name
          : (user?.displayName ?? '').split(' ').first;
      _upi.text = profile?.upiId ?? '';
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
        children: [
          Text('Your details', style: baloo(28, 700).copyWith(height: 1.1)),
          if (user != null)
            Text(
              'Signed in as ${user.email}',
              style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
            ),
          const SizedBox(height: 18),
          LabelledField(
            label: 'Name your friends see',
            controller: _name,
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 18),
          LabelledField(
            label: 'Your UPI ID',
            optional: true,
            controller: _upi,
            hint: 'name@okhdfcbank',
            keyboardType: TextInputType.emailAddress,
            help:
                'When friends tap Pay by UPI, their UPI app opens with this '
                'filled in. Only people in your groups see it. You can add it '
                'later.',
          ),
          if (_upiLooksWrong) ...[
            const SizedBox(height: 6),
            Text(
              'That does not look like a UPI ID. It is like name@bank.',
              style: mukta(14, FontWeight.w600, color: AppColors.rust),
            ),
          ],
          const SizedBox(height: 28),
          ListenableBuilder(
            listenable: Listenable.merge([_name, _upi]),
            builder: (context, _) => PrimaryButton(
              label: 'Continue',
              onPressed: _saving || _name.text.trim().isEmpty || _upiLooksWrong
                  ? null
                  : _save,
            ),
          ),
        ],
      ),
    );
  }
}
