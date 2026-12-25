import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';

/// Design 10: someone not on PaisaPal, by name, with an optional email.
/// Returns `(name, email)` to the screen that opened it.
class AddPersonScreen extends StatefulWidget {
  const AddPersonScreen({super.key});

  @override
  State<AddPersonScreen> createState() => _AddPersonScreenState();
}

class _AddPersonScreenState extends State<AddPersonScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  bool get _emailLooksWrong {
    final e = _email.text.trim();
    return e.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(
              title: 'Someone not on PaisaPal',
              onBack: () => context.pop(),
            ),
            const SizedBox(height: 12),
            Text(
              'Split with them by name. You keep their records in the group, '
              'and everyone in the group sees them.',
              style: mukta(16, FontWeight.w400),
            ),
            const SizedBox(height: 18),
            LabelledField(
              label: 'Name',
              controller: _name,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 18),
            LabelledField(
              label: 'Their email',
              optional: true,
              controller: _email,
              hint: 'diya@gmail.com',
              keyboardType: TextInputType.emailAddress,
            ),
            if (_emailLooksWrong) ...[
              const SizedBox(height: 6),
              Text(
                'That does not look like an email address.',
                style: mukta(14, FontWeight.w600, color: AppColors.rust),
              ),
            ],
            const SizedBox(height: 18),
            ListenableBuilder(
              listenable: _name,
              builder: (context, _) {
                final name = _name.text.trim().isEmpty
                    ? 'them'
                    : _name.text.trim();
                return AppCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.link, color: AppColors.indigo),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'When $name later signs in to PaisaPal with this '
                          'Google email and joins with the group code, the '
                          'app asks "Is this you?". They then take over '
                          'everything recorded under $name. You can add the '
                          'email later too.',
                          style: mukta(16, FontWeight.w400),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            ListenableBuilder(
              listenable: Listenable.merge([_name, _email]),
              builder: (context, _) => InkButton(
                label: _name.text.trim().isEmpty
                    ? 'Add'
                    : 'Add ${_name.text.trim()}',
                onPressed: _name.text.trim().isEmpty || _emailLooksWrong
                    ? null
                    : () => context.pop((
                        name: _name.text.trim(),
                        email: _email.text.trim().isEmpty
                            ? null
                            : _email.text.trim(),
                      )),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
