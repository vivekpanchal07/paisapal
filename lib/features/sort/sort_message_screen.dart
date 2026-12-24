import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/category_grid.dart';
import '../../domain/categories.dart';
import '../../domain/models.dart';
import '../../sms/sms_parser.dart';
import 'sort_screen.dart' show channelLabel;

/// "Which category?" for one waiting payment: design/screens/2-sort-message.png.
///
/// Step 2 has the core of it. "Not an expense", "Always use … for …" and
/// "Split it" come in steps 3 and 5.
class SortMessageScreen extends ConsumerStatefulWidget {
  const SortMessageScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  ConsumerState<SortMessageScreen> createState() => _SortMessageScreenState();
}

class _SortMessageScreenState extends ConsumerState<SortMessageScreen> {
  String? _picked;
  bool _saving = false;

  String get _id => widget.transactionId;

  /// The next waiting payment, or Home when there is none.
  void _goNext() {
    final pending = ref.read(pendingProvider).value ?? const [];
    final next = pending.where((t) => t.id != _id).firstOrNull;
    context.go(next == null ? '/home' : '/sort/${next.id}');
  }

  Future<void> _save(MoneyTransaction tx, List<Category> categories) async {
    if (_saving) return;
    final repo = ref.read(transactionRepositoryProvider);
    if (tx.type == TransactionType.income) {
      setState(() => _saving = true);
      await repo.markIncomeSorted(_id);
    } else {
      final name = _picked ?? guessCategory(tx.merchant);
      final category = categories.where((c) => c.name == name).firstOrNull;
      if (category == null) return;
      setState(() => _saving = true);
      await repo.sortInto(_id, category.id);
    }
    await ref.read(cancelNotificationProvider)(_id);
    if (mounted) _goNext();
  }

  @override
  Widget build(BuildContext context) {
    final tx = ref.watch(transactionProvider(_id));
    final body = ref.watch(smsBodyProvider(_id)).value;
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final pending = ref.watch(pendingProvider).value ?? const [];
    final now = ref.watch(clockProvider)();

    return SafeArea(
      child: switch (tx) {
        AsyncData(value: final tx?) => _content(
          tx: tx,
          body: body,
          categories: categories,
          pending: pending,
          now: now,
        ),
        AsyncData() => _Gone(onDone: () => context.go('/home')),
        AsyncError() => _Gone(onDone: () => context.go('/home')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _content({
    required MoneyTransaction tx,
    required String? body,
    required List<Category> categories,
    required List<MoneyTransaction> pending,
    required DateTime now,
  }) {
    final isIncome = tx.type == TransactionType.income;
    final alreadySorted = tx.status != TransactionStatus.pending;
    final position = pending.indexWhere((t) => t.id == tx.id);
    final selected = _picked ?? tx.categoryName ?? guessCategory(tx.merchant);

    final channel = body == null ? null : parseSms(body).channel;
    final details = [
      if (tx.merchant.isNotEmpty) tx.merchant,
      dayLabel(tx.occurredAt, now),
      if (channel != null) channelLabel(channel),
    ].join(', ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                alreadySorted
                    ? 'Already sorted'
                    : position >= 0
                    ? '${position + 1} of ${pending.length} to sort'
                    : 'To sort',
                style: mukta(16, FontWeight.w600, color: AppColors.mutedText),
              ),
            ),
          ],
        ),
        if (body != null) ...[
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.soft,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomRight: Radius.circular(20),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Text(
                body,
                style: mukta(15, FontWeight.w400).copyWith(height: 1.45),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${isIncome ? '+' : ''}${tx.amount.format()}',
            style: baloo(60, 800).copyWith(height: 1, letterSpacing: -1.5),
          ),
        ),
        Text(details, style: mukta(17, FontWeight.w400)),
        const SizedBox(height: 20),
        if (isIncome) ...[
          Text('Money in', style: baloo(24, 700)),
          const SizedBox(height: 8),
          Text(
            'Money in does not count as spending. Save it so it stops '
            'waiting.',
            style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
          ),
          const SizedBox(height: 20),
          InkButton(
            label: alreadySorted ? 'Done' : 'Save as money in',
            onPressed: alreadySorted ? _goNext : () => _save(tx, categories),
          ),
        ] else ...[
          Text('Which category?', style: baloo(24, 700)),
          const SizedBox(height: 16),
          CategoryGrid(
            names: [for (final c in categories) c.name],
            selected: selected,
            onSelected: (name) => setState(() => _picked = name),
          ),
          const SizedBox(height: 20),
          InkButton(
            label: alreadySorted && _picked == null ? 'Done' : 'Save as mine',
            onPressed: alreadySorted && _picked == null
                ? _goNext
                : selected == null
                ? null
                : () => _save(tx, categories),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Messages are read on this phone and never uploaded.',
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
      ],
    );
  }
}

class _Gone extends StatelessWidget {
  const _Gone({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'This payment is no longer here.',
            textAlign: TextAlign.center,
            style: mukta(17, FontWeight.w400),
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: 'Go to Home', onPressed: onDone),
        ],
      ),
    );
  }
}
