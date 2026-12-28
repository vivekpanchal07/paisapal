import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/category_grid.dart';
import '../../domain/models.dart';
import '../../sms/sms_parser.dart';
import '../categories/category_sheet.dart';
import '../friends/split_bill_screen.dart' show canSplit;
import 'sort_screen.dart' show channelLabel;

/// "Which category?" for one waiting payment: design/screens/2-sort-message.png.
/// "Split it" comes in step 5.
class SortMessageScreen extends ConsumerStatefulWidget {
  const SortMessageScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  ConsumerState<SortMessageScreen> createState() => _SortMessageScreenState();
}

class _SortMessageScreenState extends ConsumerState<SortMessageScreen> {
  String? _picked;
  bool? _alwaysUse;
  bool _notDuplicate = false;
  bool _notSettleUp = false;
  bool _notTransfer = false;

  /// For a refund: the payment it is for, or [_notLinked].
  String? _refundOf;
  static const _notLinked = '';
  bool _saving = false;

  String get _id => widget.transactionId;

  /// The next waiting payment, or Home when there is none.
  void _goNext() {
    final pending = ref.read(pendingProvider).value ?? const [];
    final next = pending.where((t) => t.id != _id).firstOrNull;
    context.go(next == null ? '/home' : '/sort/${next.id}');
  }

  /// Runs a save, clears the notifications it settles, then moves on.
  Future<void> _settle(
    Future<void> Function() save, {
    List<String> alsoClear = const [],
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await save();
      final cancel = ref.read(cancelNotificationProvider);
      for (final id in [_id, ...alsoClear]) {
        await cancel(id);
      }
      if (mounted) _goNext();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveExpense(SortDetails d, List<Category> categories) async {
    final tx = d.transaction;
    final name = _picked ?? tx.categoryName ?? d.suggested?.name;
    final category = categories.where((c) => c.name == name).firstOrNull;
    if (category == null) return;
    final repo = ref.read(transactionRepositoryProvider);
    final always = _alwaysUse ?? d.fromRule;
    await _settle(() async {
      await repo.sortInto(_id, category.id);
      if (always && tx.merchant.isNotEmpty) {
        await repo.saveMerchantRule(tx.merchant, category.id);
      }
    });
  }

  Future<void> _notExpense(SortDetails d, NotExpenseKind kind) {
    final partner = kind == NotExpenseKind.other ? null : d.transferPartner;
    return _settle(
      () => ref
          .read(transactionRepositoryProvider)
          .markNotExpense(_id, kind, partnerId: partner?.id),
      alsoClear: [?partner?.id],
    );
  }

  Future<void> _askNotExpense(SortDetails d) async {
    final kind = await showModalBottomSheet<NotExpenseKind>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => NotExpenseSheet(
        isIncome: d.transaction.type == TransactionType.income,
      ),
    );
    if (kind != null) await _notExpense(d, kind);
  }

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(sortDetailsProvider(_id));
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final pending = ref.watch(pendingProvider).value ?? const [];
    final now = ref.watch(clockProvider)();

    return SafeArea(
      child: switch (details) {
        AsyncValue(value: final d?) => _content(d, categories, pending, now),
        AsyncValue(hasValue: true) ||
        AsyncError() => _Gone(onDone: () => context.go('/home')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _content(
    SortDetails d,
    List<Category> categories,
    List<MoneyTransaction> pending,
    DateTime now,
  ) {
    final tx = d.transaction;
    final isIncome = tx.type == TransactionType.income;
    final isPending = tx.status == TransactionStatus.pending;
    final position = pending.indexWhere((t) => t.id == tx.id);
    // A friend's payment with a share for me: my share is what I sort.
    final fromFriend = tx.source == TransactionSource.split;

    final body = d.smsBody;
    final channel = body == null ? null : parseSms(body).channel;
    final details = [
      if (tx.merchant.isNotEmpty) tx.merchant,
      dayLabel(tx.occurredAt, now),
      if (channel != null) channelLabel(channel),
      if (fromFriend && tx.note.isNotEmpty) tx.note,
    ].join(', ');

    // Design 23: arrows to move between waiting payments without sorting.
    void open(int i) => context.go('/sort/${pending[i].id}');
    final browsing = isPending && position >= 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (browsing)
          Row(
            children: [
              _ArrowButton(
                tooltip: 'Previous message',
                icon: Icons.chevron_left,
                onPressed: position > 0 ? () => open(position - 1) : null,
              ),
              Expanded(
                child: Text(
                  '${position + 1} of ${pending.length} to sort',
                  textAlign: TextAlign.center,
                  style: mukta(17, FontWeight.w700),
                ),
              ),
              _ArrowButton(
                tooltip: 'Next message',
                icon: Icons.chevron_right,
                onPressed: position < pending.length - 1
                    ? () => open(position + 1)
                    : null,
              ),
            ],
          )
        else
          Text(
            isPending ? 'To sort' : 'Already sorted',
            style: mukta(16, FontWeight.w600, color: AppColors.mutedText),
          ),
        if (body != null) ...[const SizedBox(height: 8), _SmsBubble(body)],
        const SizedBox(height: 16),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            fromFriend
                ? tx.myShare.format()
                : '${isIncome ? '+' : ''}${tx.amount.format()}',
            style: baloo(60, 800).copyWith(height: 1, letterSpacing: -1.5),
          ),
        ),
        if (fromFriend) Text('Your share', style: mukta(17, FontWeight.w600)),
        Text(details, style: mukta(17, FontWeight.w400)),
        if (isPending) ..._questions(d),
        const SizedBox(height: 20),
        if (!isPending)
          InkButton(label: 'Done', onPressed: _goNext)
        else if (isIncome && d.hint == SortHint.refund)
          ..._refund(d)
        else if (isIncome)
          InkButton(
            label: 'Save as money in',
            onPressed: _saving
                ? null
                : () => _settle(
                    () => ref
                        .read(transactionRepositoryProvider)
                        .markIncomeSorted(_id),
                  ),
          )
        else
          ..._expense(d, categories),
        // Design 23: set it aside. The sheet asks what it is, so transfers
        // and card bills still show in Accounts (rule 4).
        if (isPending && !fromFriend) ...[
          const SizedBox(height: 10),
          QuietButton(
            label: isIncome ? 'Ignore, not income' : 'Ignore, not an expense',
            onPressed: _saving ? null : () => _askNotExpense(d),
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

  /// "Same payment?", "Transfer?" and "Card bill?" questions, when they apply.
  List<Widget> _questions(SortDetails d) {
    final tx = d.transaction;
    final duplicate = d.possibleDuplicate;
    final now = ref.read(clockProvider)();
    final partner = d.transferPartner;
    final cards = <Widget>[];

    // The bank message of a settle-up recorded in the app (rule 4).
    if (d.settleUp case final s? when !_notSettleUp) {
      cards.add(
        _QuestionCard(
          question:
              'Looks like your ${s.note.toLowerCase()}, ${s.amount.format()}. '
              'It will not count as spending.',
          yes: 'Yes, settle-up',
          no: 'No',
          onYes: () => _settle(
            () =>
                ref.read(transactionRepositoryProvider).linkSettleUp(_id, s.id),
          ),
          onNo: () => setState(() => _notSettleUp = true),
        ),
      );
    }

    if (duplicate != null && !_notDuplicate) {
      final who = duplicate.merchant.isEmpty ? '' : ' at ${duplicate.merchant}';
      final minutes = tx.occurredAt
          .difference(duplicate.occurredAt)
          .inMinutes
          .abs();
      cards.add(
        _QuestionCard(
          question: duplicate.source != TransactionSource.sms
              ? 'Same payment as the ${duplicate.amount.format()} you added'
                    '${duplicate.merchant.isEmpty ? '' : ' for ${duplicate.merchant}'}'
                    ', ${dayLabel(duplicate.occurredAt, now)}? '
                    'Then it counts once.'
              : tx.source == TransactionSource.split
              ? 'Same payment as ${duplicate.amount.format()}$who, '
                    '${dayLabel(duplicate.occurredAt, now)}? '
                    'Then it counts once.'
              : 'Same payment as ${duplicate.amount.format()}$who, '
                    '${minutes == 0 ? 'at the same time' : '$minutes min apart'}?',
          yes: 'Same payment',
          no: 'Different',
          onYes: () => _settle(
            () => ref.read(transactionRepositoryProvider).markDuplicate(_id),
          ),
          onNo: () => setState(() => _notDuplicate = true),
        ),
      );
    }

    final cardBill = d.hint == SortHint.cardBill;
    if ((partner != null || cardBill) && !_notTransfer) {
      final isOut = tx.type == TransactionType.expense;
      final from = isOut ? d.accountName : d.partnerAccountName;
      final to = isOut ? d.partnerAccountName : d.accountName;
      final route = partner == null || from == null || to == null
          ? ''
          : ' from $from to $to';
      cards.add(
        _QuestionCard(
          question: cardBill
              ? 'Looks like a credit card bill payment$route. '
                    'It will not count as spending.'
              : 'Looks like a transfer$route. It will not count as spending.',
          yes: cardBill ? 'Yes, card bill' : 'Yes, transfer',
          no: 'No',
          onYes: () => _notExpense(
            d,
            cardBill ? NotExpenseKind.cardBill : NotExpenseKind.ownTransfer,
          ),
          onNo: () => setState(() => _notTransfer = true),
        ),
      );
    }

    return [
      for (final card in cards) ...[const SizedBox(height: 16), card],
    ];
  }

  List<Widget> _expense(SortDetails d, List<Category> categories) {
    final tx = d.transaction;
    final selected = _picked ?? tx.categoryName ?? d.suggested?.name;
    final always = _alwaysUse ?? d.fromRule;
    return [
      Text('Which category?', style: baloo(24, 700)),
      const SizedBox(height: 16),
      CategoryGrid(
        names: [for (final c in categories) c.name],
        selected: selected,
        onSelected: (name) => setState(() => _picked = name),
        onNew: () async {
          final name = await showCategorySheet(context);
          if (name != null && mounted) setState(() => _picked = name);
        },
      ),
      if (tx.merchant.isNotEmpty && selected != null) ...[
        const SizedBox(height: 8),
        CheckboxListTile(
          value: always,
          onChanged: (v) => setState(() => _alwaysUse = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          activeColor: AppColors.ink,
          title: Text(
            'Always use $selected for ${tx.merchant}',
            style: mukta(16, FontWeight.w400),
          ),
        ),
      ],
      const SizedBox(height: 12),
      // Design 2: "Split it" and "Save as mine" side by side.
      Row(
        children: [
          if (canSplit(tx)) ...[
            Expanded(
              child: _SplitButton(
                onPressed: selected == null || _saving
                    ? null
                    : () => context.go(
                        Uri(
                          path: '/sort/$_id/split',
                          queryParameters: {'category': selected},
                        ).toString(),
                      ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: InkButton(
              label: 'Save as mine',
              onPressed: selected == null || _saving
                  ? null
                  : () => _saveExpense(d, categories),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _refund(SortDetails d) {
    final candidates = d.refundCandidates;
    final picked =
        _refundOf ?? (candidates.isEmpty ? _notLinked : candidates.first.id);
    return [
      Text('Refund of which payment?', style: baloo(24, 700)),
      const SizedBox(height: 8),
      if (candidates.isEmpty)
        Text(
          'No earlier payment to the same shop or of the same amount was '
          'found in the last 90 days, so it can only be saved as money in. '
          'Money in does not lower your spending.',
          style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
        ),
      RadioGroup<String>(
        groupValue: picked,
        onChanged: (v) => setState(() => _refundOf = v),
        child: Column(
          children: [
            for (final p in candidates)
              RadioListTile<String>(
                value: p.id,
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.ink,
                title: Text(
                  '${p.amount.format()} ${p.title}',
                  style: mukta(16, FontWeight.w600),
                ),
                subtitle: Text(
                  '${p.categoryName ?? ''}, ${shortDate(p.occurredAt)}',
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
              ),
            RadioListTile<String>(
              value: _notLinked,
              contentPadding: EdgeInsets.zero,
              activeColor: AppColors.ink,
              title: Text(
                'Not linked to a payment',
                style: mukta(16, FontWeight.w600),
              ),
              subtitle: Text(
                'Saved as money in.',
                style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      InkButton(
        label: 'Save refund',
        onPressed: _saving
            ? null
            : () => _settle(() {
                final repo = ref.read(transactionRepositoryProvider);
                return picked == _notLinked
                    ? repo.markIncomeSorted(_id)
                    : repo.linkRefund(_id, picked);
              }),
      ),
    ];
  }
}

/// A 48 dp white square with an arrow; faded when there is nowhere to go.
class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 28),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.ink,
        disabledBackgroundColor: AppColors.card.withValues(alpha: 0.4),
        disabledForegroundColor: AppColors.ink.withValues(alpha: 0.4),
        fixedSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
    );
  }
}

/// "Split it": Shared with Ink text, as in design 2.
class _SplitButton extends StatelessWidget {
  const _SplitButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.shared,
        foregroundColor: AppColors.ink,
        disabledBackgroundColor: AppColors.line,
        disabledForegroundColor: AppColors.mutedText,
        minimumSize: const Size(48, 56),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        textStyle: mukta(17, FontWeight.w700),
      ),
      child: const Text('Split it'),
    );
  }
}

class _SmsBubble extends StatelessWidget {
  const _SmsBubble(this.body);

  final String body;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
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
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.yes,
    required this.no,
    required this.onYes,
    required this.onNo,
  });

  final String question;
  final String yes;
  final String no;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(question, style: mukta(16, FontWeight.w600)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: QuietButton(label: yes, onPressed: onYes),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: QuietButton(label: no, onPressed: onNo),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class NotExpenseSheet extends StatelessWidget {
  const NotExpenseSheet({super.key, required this.isIncome});

  final bool isIncome;

  @override
  Widget build(BuildContext context) {
    Widget option(NotExpenseKind kind, String title, String detail) => ListTile(
      minTileHeight: 64,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(title, style: mukta(17, FontWeight.w600)),
      subtitle: Text(
        detail,
        style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
      ),
      onTap: () => Navigator.pop(context, kind),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                isIncome ? 'What is this money?' : 'What is this payment?',
                style: baloo(22, 700),
              ),
            ),
            option(
              NotExpenseKind.ownTransfer,
              isIncome ? 'From my own account' : 'Transfer to my own account',
              'Money moved between my accounts.',
            ),
            option(
              NotExpenseKind.cardBill,
              'Credit card bill',
              'Paying off a credit card.',
            ),
            option(
              NotExpenseKind.other,
              'Something else',
              'Not spending, and not counted anywhere.',
            ),
          ],
        ),
      ),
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
