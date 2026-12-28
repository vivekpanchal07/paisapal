import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/category_grid.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/models.dart';
import '../../domain/payment_apps.dart';
import '../../sms/sms_parser.dart';
import '../categories/category_sheet.dart';
import '../friends/split_bill_screen.dart' show canSplit;
import '../sort/sort_message_screen.dart' show NotExpenseSheet;
import '../sort/sort_screen.dart' show channelLabel;
import 'add_payment_screen.dart';

/// Tapping a payment in Recent or Recently sorted. One typed in by
/// hand opens its edit screen (designs 30 and 43); anything else opens design 29.
class PaymentScreen extends ConsumerWidget {
  const PaymentScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(sortDetailsProvider(transactionId));
    return switch (details) {
      AsyncValue(value: final d?)
          when d.transaction.source == TransactionSource.manual &&
              !d.transaction.isSharedWithFriends =>
        AddPaymentScreen(existing: d.transaction),
      AsyncValue(value: final d?) => _Payment(details: d),
      AsyncValue(hasValue: true) || AsyncError() => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BackHeader(title: 'Payment', onBack: () => _leave(context)),
                const SizedBox(height: 12),
                Text(
                  'This payment is no longer here.',
                  style: mukta(17, FontWeight.w400),
                ),
              ],
            ),
          ),
        ),
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

void _leave(BuildContext context) =>
    context.canPop() ? context.pop() : context.go('/home');

class _Payment extends ConsumerStatefulWidget {
  const _Payment({required this.details});

  final SortDetails details;

  @override
  ConsumerState<_Payment> createState() => _PaymentState();
}

class _PaymentState extends ConsumerState<_Payment> {
  late final _note = TextEditingController(text: _tx.note);
  String? _picked;
  bool _saving = false;

  MoneyTransaction get _tx => widget.details.transaction;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Only my own sorted payments have a category and a note to change.
  bool get _editable =>
      _tx.type == TransactionType.expense &&
      _tx.status == TransactionStatus.sorted &&
      !_tx.isSettleUp;

  bool get _noteEditable => _editable && _tx.source == TransactionSource.sms;

  Future<void> _save(List<Category> categories) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(transactionRepositoryProvider);
    final name = _picked;
    if (name != null && name != _tx.categoryName) {
      final category = categories.where((c) => c.name == name).firstOrNull;
      if (category != null) await repo.sortInto(_tx.id, category.id);
    }
    if (_noteEditable && _note.text.trim() != _tx.note) {
      await repo.setNote(_tx.id, _note.text);
    }
    if (mounted) _leave(context);
  }

  Future<void> _ignore() async {
    final kind = await showModalBottomSheet<NotExpenseKind>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => const NotExpenseSheet(isIncome: false),
    );
    if (kind == null) return;
    await ref.read(transactionRepositoryProvider).markNotExpense(_tx.id, kind);
    if (mounted) _leave(context);
  }

  Future<void> _newCategory() async {
    final name = await showCategorySheet(context);
    if (name != null && mounted) setState(() => _picked = name);
  }

  void _openGroup() {
    final groups = ref.read(groupsProvider).value ?? const [];
    final g = groups.where((g) => g.id == _tx.sharedGroupId).firstOrNull;
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    context.go(g == null ? '/split' : groupHome(g, uid));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.details;
    final tx = _tx;
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final now = ref.watch(clockProvider)();
    final body = d.smsBody;
    // One split off again is only named in its card.
    final shown = [
      for (final m in d.messages)
        if (m.state != MessageState.separate) m,
    ];
    final named =
        d.messages.length > 1 ||
        d.messages.any((m) => m.source != MessageSource.sms);
    final channel = body == null ? null : parseSms(body).channel;
    final fromFriend = tx.source == TransactionSource.split;
    final selected = _picked ?? tx.categoryName;
    final where = [
      if (tx.merchant.isNotEmpty) tx.merchant,
      shortDate(tx.occurredAt),
      if (channel != null) channelLabel(channel),
      ?d.accountName,
    ].join(', ');

    final String? status = switch (tx) {
      MoneyTransaction(status: TransactionStatus.pending) =>
        'Waiting to be sorted.',
      MoneyTransaction(isSettleUp: true) =>
        'A settle-up with a friend. Not counted as spending.',
      MoneyTransaction(status: TransactionStatus.ignored) =>
        'Set aside. Not counted as spending.',
      MoneyTransaction(type: TransactionType.transfer) =>
        '${tx.note.isEmpty ? 'Transfer' : tx.note}. Not counted as spending.',
      MoneyTransaction(type: TransactionType.income) =>
        tx.isRefund ? 'A refund.' : 'Money in.',
      _ => null,
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(title: 'Payment', onBack: () => _leave(context)),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                fromFriend ? tx.myShare.format() : tx.amount.format(),
                style: baloo(60, 800).copyWith(height: 1, letterSpacing: -1.5),
              ),
            ),
            if (fromFriend)
              Text('Your share', style: mukta(17, FontWeight.w600)),
            Text(where, style: mukta(17, FontWeight.w400)),
            if (body != null) ...[
              for (final m in shown) ...[
                const SizedBox(height: 14),
                _MessageBubble(message: m, named: named),
              ],
              const SizedBox(height: 4),
              Text(
                "The amount comes from your bank message, so it can't be "
                'changed.',
                style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
              ),
              for (final m in d.messages)
                if (m.state == MessageState.merged ||
                    m.state == MessageState.separate) ...[
                  const SizedBox(height: 16),
                  _CountedOnceCard(
                    message: m,
                    apart: m.receivedAt
                        .difference(d.messages.first.receivedAt)
                        .abs(),
                  ),
                ],
            ],
            if (status case final s?) ...[
              const SizedBox(height: 16),
              AppCard(child: Text(s, style: mukta(16, FontWeight.w600))),
              if (tx.status == TransactionStatus.pending) ...[
                const SizedBox(height: 12),
                InkButton(
                  label: 'Sort it',
                  onPressed: () => context.go('/sort/${tx.id}'),
                ),
              ],
            ],
            if (tx.isSharedWithFriends && !tx.isSettleUp) ...[
              const SizedBox(height: 16),
              AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Split with friends. Your share is '
                        '${tx.myShare.format()}.',
                        style: mukta(16, FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: _openGroup,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.indigo,
                        minimumSize: const Size(48, 44),
                        textStyle: mukta(16, FontWeight.w600),
                      ),
                      child: const Text('Open in group'),
                    ),
                  ],
                ),
              ),
            ],
            if (_editable) ...[
              if (_noteEditable) ...[
                const SizedBox(height: 16),
                LabelledField(
                  label: 'Note',
                  optional: true,
                  controller: _note,
                  hint: 'Birthday dinner',
                  textCapitalization: TextCapitalization.sentences,
                ),
              ],
              const SizedBox(height: 18),
              Text('Category', style: baloo(20, 700)),
              const SizedBox(height: 10),
              CategoryGrid(
                names: [for (final c in categories) c.name],
                selected: selected,
                onSelected: (name) => setState(() => _picked = name),
                onNew: _newCategory,
              ),
              const SizedBox(height: 16),
              if (canSplit(tx)) ...[
                FilledButton(
                  onPressed: _saving || selected == null
                      ? null
                      : () => context.go(
                          Uri(
                            path: '/sort/${tx.id}/split',
                            queryParameters: {'category': selected},
                          ).toString(),
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.shared,
                    foregroundColor: AppColors.ink,
                    minimumSize: const Size(48, 52),
                    elevation: 0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(16)),
                    ),
                    textStyle: mukta(17, FontWeight.w700),
                  ),
                  child: const Text('Split it with friends'),
                ),
                const SizedBox(height: 10),
              ],
              InkButton(
                label: _saving ? 'Saving…' : 'Save',
                onPressed: _saving ? null : () => _save(categories),
              ),
              if (!tx.isSharedWithFriends)
                TextButton(
                  onPressed: _saving ? null : _ignore,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.indigo,
                    minimumSize: const Size(48, 48),
                    textStyle: mukta(16, FontWeight.w600),
                  ),
                  child: const Text('Ignore, not an expense'),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              'Messages are read on this phone and never uploaded. '
              '${dayLabel(tx.occurredAt, now)}.',
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Axis Bank app", "SMS".
String _placeOf(PaymentMessage m) => switch (m.source) {
  MessageSource.sms => 'SMS',
  MessageSource.email => 'Email',
  MessageSource.notification => switch (paymentAppName(m.app)) {
    final name? => '$name app',
    null => 'App notification',
  },
};

/// A message as it came. With [named], where from and when (design 49).
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.named});

  final PaymentMessage message;
  final bool named;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (named) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                _placeOf(message),
                style: mukta(14, FontWeight.w600, color: AppColors.mutedText),
              ),
            ),
            Text(
              clockTime(message.receivedAt),
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ),
        const SizedBox(height: 4),
      ],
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            message.body,
            style: mukta(15, FontWeight.w400).copyWith(height: 1.45),
          ),
        ),
      ),
    ],
  );
}

/// Design 49: two messages counted as one payment, with Undo, and back.
class _CountedOnceCard extends ConsumerStatefulWidget {
  const _CountedOnceCard({required this.message, required this.apart});

  final PaymentMessage message;
  final Duration apart;

  @override
  ConsumerState<_CountedOnceCard> createState() => _CountedOnceCardState();
}

class _CountedOnceCardState extends ConsumerState<_CountedOnceCard> {
  bool _busy = false;

  Future<void> _change(bool merged) async {
    setState(() => _busy = true);
    final repo = ref.read(transactionRepositoryProvider);
    try {
      await (merged
          ? repo.undoMerge(widget.message.id)
          : repo.mergeAgain(widget.message.id));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final merged = widget.message.state == MessageState.merged;
    final minutes = widget.apart.inMinutes;
    final from = switch (widget.message.source) {
      MessageSource.sms => 'SMS',
      _ => 'the ${_placeOf(widget.message)}',
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.pal,
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    merged ? 'Counted once' : 'Now two payments',
                    style: mukta(17, FontWeight.w700),
                  ),
                  Text(
                    merged
                        ? switch (minutes) {
                            0 => 'Same amount, at the same time.',
                            1 => 'Same amount, 1 minute apart.',
                            _ => 'Same amount, $minutes minutes apart.',
                          }
                        : 'The one from $from is waiting in Sort.',
                    style: mukta(15, FontWeight.w400),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: _busy ? null : () => _change(merged),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.card,
                foregroundColor: AppColors.ink,
                minimumSize: const Size(48, 48),
                elevation: 0,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                ),
                textStyle: mukta(16, FontWeight.w700),
              ),
              child: Text(merged ? 'Undo' : 'Count once'),
            ),
          ],
        ),
      ),
    );
  }
}
