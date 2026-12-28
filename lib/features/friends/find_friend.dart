import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/shared.dart';
import '../../domain/shared_repositories.dart';

/// Looks someone up by email, for Add a friend and Add people.
mixin FindByEmail<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final email = TextEditingController();

  /// The name typed when nobody has the email.
  final newName = TextEditingController();

  FoundFriend? found;

  /// The email nobody was found with.
  String? notFound;
  bool finding = false;
  String? findProblem;

  /// The email the answer on screen is for.
  String _asked = '';

  String get _typed => email.text.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    email.addListener(_onEmail);
  }

  @override
  void dispose() {
    email.dispose();
    newName.dispose();
    super.dispose();
  }

  // Another email: the answer on screen no longer belongs to it.
  void _onEmail() {
    if (_typed == _asked) return;
    if (found != null || notFound != null || findProblem != null) {
      setState(_clear);
    }
  }

  void _clear() {
    found = null;
    notFound = null;
    findProblem = null;
    newName.clear();
  }

  Future<void> find() async {
    final asked = _typed;
    if (finding) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _clear();
      _asked = asked;
      if (!looksLikeEmail(asked)) {
        findProblem = 'That does not look like an email address.';
      } else if (asked ==
          ref.read(authRepositoryProvider).currentUser?.email.toLowerCase()) {
        findProblem = 'That is your own email.';
      } else {
        finding = true;
      }
    });
    if (!finding) return;
    FoundFriend? answer;
    String? problem;
    try {
      answer = await ref.read(friendRepositoryProvider).find(asked);
    } catch (_) {
      problem = 'Could not look. Check the internet connection and try again.';
    }
    if (!mounted) return;
    setState(() {
      finding = false;
      if (_typed != asked) return;
      found = answer;
      findProblem = problem;
      if (answer == null && problem == null) notFound = asked;
    });
  }

  /// The email box, Find and any problem.
  List<Widget> findFields({required String label, required String hint}) => [
    LabelledField(
      label: label,
      controller: email,
      hint: hint,
      keyboardType: TextInputType.emailAddress,
    ),
    if (findProblem case final p?) ...[
      const SizedBox(height: 6),
      Text(p, style: mukta(14, FontWeight.w600, color: AppColors.rust)),
    ],
    const SizedBox(height: 12),
    QuietButton(
      label: finding ? 'Looking…' : 'Find',
      onPressed: finding ? null : find,
    ),
  ];

  /// Design 38: nobody has this email, so add them by name.
  Widget notFoundCard() => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('No one found with this email', style: mukta(17, FontWeight.w700)),
        Text(
          'They may not use PaisaPal yet. Add them by name and start '
          'splitting now. When they sign in with this email, they get your '
          'request and your bills with them carry over.',
          style: mukta(15, FontWeight.w400, color: AppColors.mutedText),
        ),
        const SizedBox(height: 12),
        LabelledField(
          label: 'Name',
          controller: newName,
          textCapitalization: TextCapitalization.words,
        ),
      ],
    ),
  );
}
