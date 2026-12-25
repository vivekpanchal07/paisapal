import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/segmented_choice.dart';
import '../../domain/models.dart';
import '../../domain/shared.dart';

/// Design 3, "Split the bill".
///
/// From the Sort screen ([transactionId] and [categoryName]): one of my own
/// payments, paid by me, its amount fixed. From a group page ([groupId]):
/// a new expense with a title, an amount and any payer. With [expenseId] as
/// well: that bill, to change or delete. Everyone in the group sees the
/// change.
class SplitBillScreen extends ConsumerStatefulWidget {
  const SplitBillScreen({
    super.key,
    this.transactionId,
    this.categoryName,
    this.groupId,
    this.expenseId,
  });

  final String? transactionId;
  final String? categoryName;
  final String? groupId;
  final String? expenseId;

  @override
  ConsumerState<SplitBillScreen> createState() => _SplitBillScreenState();
}

class _SplitBillScreenState extends ConsumerState<SplitBillScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _inputs = <String, TextEditingController>{};
  String? _groupId;
  String? _paidBy;
  SplitMode _mode = SplitMode.equal;
  final _out = <String>{};
  bool _saving = false;

  /// Editing: the bill as it was, once loaded, and whether its amount came
  /// from my bank SMS (then it stays fixed).
  SharedExpense? _editing;
  bool _amountFixed = false;

  bool get _fromPayment => widget.transactionId != null;
  bool get _isEdit => widget.expenseId != null;

  @override
  void initState() {
    super.initState();
    _groupId = widget.groupId;
    _title.addListener(_changed);
    _amount.addListener(_changed);
    if (widget.expenseId case final id?) {
      ref
          .read(transactionRepositoryProvider)
          .bySharedExpenseId(id)
          .then(
            (tx) => mounted && tx?.source == TransactionSource.sms
                ? setState(() => _amountFixed = true)
                : null,
          );
    }
  }

  /// Fills the form from the bill once, the first time it is there.
  void _fill(SharedExpense e, List<Person> everyone) {
    if (_editing != null) return;
    _editing = e;
    _title.text = e.title;
    final rupees = e.amount.paise ~/ 100;
    final paise = e.amount.paise % 100;
    _amount.text = paise == 0
        ? '$rupees'
        : '$rupees.${paise.toString().padLeft(2, '0')}';
    _paidBy = e.paidBy;
    // Percent and shares can't be worked back from the amounts, so those
    // bills open in Amount.
    _mode = e.splitMode == SplitMode.equal ? SplitMode.equal : SplitMode.amount;
    for (final p in everyone) {
      final share = e.shares[p.id];
      if (share == null || share.isZero) {
        _out.add(p.id);
      } else if (_mode == SplitMode.amount) {
        _input(p.id).text = (share.paise / 100).toStringAsFixed(
          share.paise % 100 == 0 ? 0 : 2,
        );
      }
    }
  }

  Future<void> _saveEdit({
    required SharedGroup group,
    required Money total,
    required String title,
    required Map<String, Money> shares,
    required String myId,
  }) async {
    final e = _editing!;
    if (_saving) return;
    setState(() => _saving = true);
    await ref
        .read(sharedRepositoryProvider)
        .updateExpense(
          SharedExpense(
            id: e.id,
            groupId: e.groupId,
            title: title,
            amount: total,
            date: e.date,
            paidBy: _paidBy ?? e.paidBy,
            shares: shares,
            splitMode: _mode,
            createdBy: e.createdBy,
          ),
        );
    if (mounted) context.go(groupHome(group, myId));
  }

  Future<void> _delete(SharedGroup group, String myId) async {
    final e = _editing!;
    final yes = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Delete ${e.title.isEmpty ? 'this bill' : e.title}?',
                style: baloo(22, 700),
              ),
              const SizedBox(height: 6),
              Text(
                'It goes for everyone in ${group.titleFor(myId)}, and who '
                'owes whom changes.',
                style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.rust,
                  foregroundColor: AppColors.card,
                  minimumSize: const Size(48, 56),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                  ),
                  textStyle: mukta(17, FontWeight.w700),
                ),
                child: const Text('Delete'),
              ),
              const SizedBox(height: 10),
              QuietButton(
                label: 'Keep it',
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
    if (yes != true) return;
    await ref.read(sharedRepositoryProvider).deleteExpense(group.id, e.id);
    if (mounted) context.go(groupHome(group, myId));
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _input(String personId) => _inputs.putIfAbsent(
    personId,
    () => TextEditingController()..addListener(_changed),
  );

  /// What each person typed, as the split mode reads it.
  Map<String, int> _typed(List<String> people) => {
    for (final p in people)
      p: switch (_mode) {
        SplitMode.amount => Money.tryParse(_input(p).text)?.paise ?? 0,
        SplitMode.percent ||
        SplitMode.shares => int.tryParse(_input(p).text.trim()) ?? 0,
        SplitMode.equal => 0,
      },
  };

  Future<void> _save({
    required SharedGroup group,
    required Money total,
    required String title,
    required Map<String, Money> shares,
    required String myId,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    final shared = ref.read(sharedRepositoryProvider);
    final id = shared.newExpenseId(group.id);
    final paidBy = _paidBy ?? myId;

    final txId = widget.transactionId;
    if (txId != null) {
      // Link my own payment first, so the sync finds it and adds no copy.
      // Read from the database: the categories list may not be loaded yet.
      final categories = await ref.read(categoryRepositoryProvider).active();
      final category = categories
          .where((c) => c.name == widget.categoryName)
          .firstOrNull;
      final myIds = myIdsIn(group, myId);
      final myShare = myIds.fold(
        Money.zero,
        (s, p) => s + (shares[p] ?? Money.zero),
      );
      await ref
          .read(transactionRepositoryProvider)
          .linkSplit(
            txId,
            groupId: group.id,
            expenseId: id,
            myShare: myShare,
            categoryId: category?.id ?? categories.first.id,
          );
      await ref.read(cancelNotificationProvider)(txId);
    }

    await shared.addExpense(
      id: id,
      groupId: group.id,
      title: title,
      amount: total,
      date: DateTime.now().toUtc(),
      paidBy: paidBy,
      shares: shares,
      splitMode: _mode,
    );
    if (!mounted) return;
    if (txId != null) {
      final pending = ref.read(pendingProvider).value ?? const [];
      final next = pending.where((t) => t.id != txId).firstOrNull;
      context.go(next == null ? '/home' : '/sort/${next.id}');
    } else {
      context.go(groupHome(group, myId));
    }
  }

  Widget _chip(SharedGroup g, String myId) => ChoiceChip(
    label: Text(g.titleFor(myId)),
    selected: g.id == _groupId,
    onSelected: (_) => setState(() {
      _groupId = g.id;
      _out.clear();
      _paidBy = null;
    }),
    labelStyle: mukta(16, FontWeight.w600),
    selectedColor: AppColors.marigold,
    backgroundColor: AppColors.card,
    side: BorderSide.none,
    showCheckmark: false,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final groups = ref.watch(groupsProvider).value ?? const [];
    final tx = _fromPayment
        ? ref.watch(transactionProvider(widget.transactionId!)).value
        : null;

    if (user == null) {
      return SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            BackHeader(title: 'Split the bill', onBack: _back),
            const SizedBox(height: 12),
            Text(
              'Sign in on the Split tab first, so friends see their share.',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Go to Split',
              onPressed: () => context.go('/split'),
            ),
          ],
        ),
      );
    }

    // Friends (one-to-one splits) first, then groups, as in design 20.
    // Archived ones are left out, unless this page was opened from one.
    final overview = ref.watch(friendsOverviewProvider).value;
    bool offered(SharedGroup g) =>
        g.id == widget.groupId || !(overview?.isArchived(g.id) ?? false);
    final direct = [
      for (final g in groups)
        if (g.isDirect && offered(g)) g,
    ]..sort((a, b) => a.titleFor(user.uid).compareTo(b.titleFor(user.uid)));
    final plain = [
      for (final g in groups)
        if (!g.isDirect && offered(g)) g,
    ];
    final choices = [...direct, ...plain];
    _groupId ??= choices.isNotEmpty ? choices.first.id : null;
    final group = groups.where((g) => g.id == _groupId).firstOrNull;
    if (_isEdit && _editing == null && group != null) {
      final bills = ref.watch(groupExpensesProvider(group.id)).value;
      final e = bills?.where((x) => x.id == widget.expenseId).firstOrNull;
      if (e != null) {
        // After this frame: filling the fields sets state.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _fill(e, group.people));
        });
      }
    }
    final total = _fromPayment
        ? (tx?.amount ?? Money.zero)
        : _amountFixed && _editing != null
        ? _editing!.amount
        : (Money.tryParse(_amount.text) ?? Money.zero);
    final title = _fromPayment ? (tx?.merchant ?? '') : _title.text.trim();
    final myId = user.uid;
    final paidBy = _paidBy ?? myId;

    final everyone = group?.people ?? const <Person>[];
    final inSplit = [
      for (final p in everyone)
        if (!_out.contains(p.id)) p.id,
    ];
    final result = total.isZero || group == null
        ? null
        : splitBill(
            total: total,
            mode: _mode,
            people: inSplit,
            inputs: _typed(inSplit),
          );
    final shares = result?.shares;
    final myIds = group == null ? {myId} : myIdsIn(group, myId);
    final myShare = shares == null
        ? Money.zero
        : myIds.fold(Money.zero, (s, p) => s + (shares[p] ?? Money.zero));
    final iPaid = myIds.contains(paidBy);
    final canSave =
        !_saving &&
        group != null &&
        shares != null &&
        !total.isZero &&
        (!(_fromPayment) || tx != null) &&
        (_fromPayment || title.isNotEmpty);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: _isEdit ? 'Edit bill' : 'Split the bill',
            onBack: _back,
          ),
          const SizedBox(height: 8),
          if (_fromPayment) ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                total.format(),
                style: baloo(60, 800).copyWith(height: 1, letterSpacing: -1.5),
              ),
            ),
            Text(
              // "Spice Court, Food. You paid."
              '${[if (title.isNotEmpty) title, ?widget.categoryName].join(', ')}'
              '. You paid.',
              style: mukta(17, FontWeight.w400),
            ),
          ] else ...[
            LabelledField(
              label: 'What for',
              controller: _title,
              hint: 'Beach shack dinner',
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            if (_amountFixed) ...[
              Text('Amount', style: mukta(16, FontWeight.w600)),
              Text(total.format(), style: baloo(32, 800)),
              Text(
                'From your bank message, so it stays the same.',
                style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
              ),
            ] else
              LabelledField(
                label: 'Amount',
                controller: _amount,
                hint: '₹2,400',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [amountInputFormatter],
              ),
          ],
          const SizedBox(height: 16),
          if (groups.isEmpty)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add a friend or make a group first, then split with them.',
                    style: mukta(16, FontWeight.w400),
                  ),
                  const SizedBox(height: 10),
                  QuietButton(
                    label: 'Add friend',
                    onPressed: () => context.go('/split/add-friend'),
                  ),
                  const SizedBox(height: 8),
                  QuietButton(
                    label: 'New group',
                    onPressed: () => context.go('/split/new-group'),
                  ),
                ],
              ),
            )
          else ...[
            if (widget.groupId == null) ...[
              Text('Split with', style: mukta(16, FontWeight.w600)),
              if (direct.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Friends',
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final g in direct) _chip(g, myId)],
                ),
              ],
              if (plain.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Groups',
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final g in plain) _chip(g, myId)],
                ),
              ],
              const SizedBox(height: 16),
            ],
            if (!_fromPayment && group != null) ...[
              Text('Paid by', style: mukta(16, FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // A bill from my bank SMS: I paid it.
                  for (final p in everyone)
                    if (!_amountFixed || p.id == paidBy)
                      ChoiceChip(
                        label: Text(p.id == myId ? 'You' : p.name),
                        selected: p.id == paidBy,
                        onSelected: (_) => setState(() => _paidBy = p.id),
                        labelStyle: mukta(16, FontWeight.w600),
                        selectedColor: AppColors.marigold,
                        backgroundColor: AppColors.card,
                        side: BorderSide.none,
                        showCheckmark: false,
                      ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            SegmentedChoice<SplitMode>(
              options: const [
                (SplitMode.equal, 'Equal'),
                (SplitMode.amount, 'Amount'),
                (SplitMode.percent, 'Percent'),
                (SplitMode.shares, 'Shares'),
              ],
              selected: _mode,
              onSelected: (m) => setState(() => _mode = m),
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Column(
                children: [
                  for (final (i, p) in everyone.indexed)
                    _PersonLine(
                      name: p.id == myId ? 'You' : p.name,
                      included: !_out.contains(p.id),
                      // I am always in a split of my own payment.
                      locked: p.id == myId && _fromPayment,
                      first: i == 0,
                      mode: _mode,
                      share: shares?[p.id],
                      input: _input(p.id),
                      onToggle: (on) => setState(
                        () => on ? _out.remove(p.id) : _out.add(p.id),
                      ),
                    ),
                ],
              ),
            ),
            if (result?.problem case final problem?) ...[
              const SizedBox(height: 8),
              Text(switch (problem) {
                SplitProblem.amountsDoNotAddUp =>
                  'The amounts must add up to ${total.format()}.',
                SplitProblem.percentNot100 =>
                  'The percents must add up to 100.',
                SplitProblem.noShares => 'Give someone at least one share.',
                SplitProblem.noPeople => 'Tick at least one person.',
                SplitProblem.negative => 'Amounts cannot be below zero.',
              }, style: mukta(15, FontWeight.w600, color: AppColors.rust)),
            ],
            // A one-to-one split stays between the two of you.
            if (group?.isDirect != true)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: group == null
                      ? null
                      : () async {
                          final person = await context
                              .push<({String name, String? email})>(
                                '/split/add-person',
                              );
                          if (person == null) return;
                          await ref
                              .read(sharedRepositoryProvider)
                              .addGuest(
                                group.id,
                                name: person.name,
                                email: person.email,
                              );
                        },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.indigo,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    textStyle: mukta(16, FontWeight.w600),
                  ),
                  child: const Text('Add someone not on PaisaPal'),
                ),
              ),
            const SizedBox(height: 12),
            _Summary(
              mine: myShare,
              back: iPaid ? total - myShare : Money.zero,
              owe: iPaid ? Money.zero : myShare,
              categoryName: widget.categoryName,
              payerName: group?.nameOf(paidBy) ?? '',
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: _saving
                  ? 'Saving…'
                  : _isEdit
                  ? 'Save changes'
                  : 'Save split',
              onPressed: canSave && (!_isEdit || _editing != null)
                  ? () => (_isEdit ? _saveEdit : _save)(
                      group: group,
                      total: total,
                      title: title,
                      shares: shares,
                      myId: myId,
                    )
                  : null,
            ),
            if (_isEdit && _editing != null && group != null)
              TextButton(
                onPressed: _saving ? null : () => _delete(group, myId),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.rust,
                  minimumSize: const Size(48, 48),
                  textStyle: mukta(16, FontWeight.w600),
                ),
                child: const Text('Delete this bill'),
              ),
          ],
        ],
      ),
    );
  }

  void _back() {
    if (widget.transactionId != null) {
      context.go('/sort/${widget.transactionId}');
    } else if (widget.groupId case final id?) {
      final groups = ref.read(groupsProvider).value ?? const [];
      final g = groups.where((g) => g.id == id).firstOrNull;
      final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      context.go(g == null ? '/split/group/$id' : groupHome(g, uid));
    } else {
      context.go('/split');
    }
  }
}

class _PersonLine extends StatelessWidget {
  const _PersonLine({
    required this.name,
    required this.included,
    required this.locked,
    required this.first,
    required this.mode,
    required this.share,
    required this.input,
    required this.onToggle,
  });

  final String name;
  final bool included;
  final bool locked;
  final bool first;
  final SplitMode mode;
  final Money? share;
  final TextEditingController input;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final showInput = included && mode != SplitMode.equal;
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Checkbox(
            value: included,
            onChanged: locked ? null : (v) => onToggle(v ?? false),
            activeColor: AppColors.ink,
          ),
          const SizedBox(width: 4),
          Expanded(child: Text(name, style: mukta(17, FontWeight.w600))),
          if (showInput)
            SizedBox(
              width: 96,
              child: TextField(
                controller: input,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  mode == SplitMode.amount
                      ? amountInputFormatter
                      : FilteringTextInputFormatter.digitsOnly,
                ],
                textAlign: TextAlign.end,
                style: mukta(17, FontWeight.w700),
                decoration: InputDecoration(
                  prefixText: mode == SplitMode.amount ? '₹' : null,
                  suffixText: switch (mode) {
                    SplitMode.percent => '%',
                    SplitMode.shares => '×',
                    _ => null,
                  },
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.ground,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            )
          else
            Text(
              included ? (share ?? Money.zero).format() : 'Not in',
              style: mukta(
                17,
                FontWeight.w700,
                color: included ? AppColors.ink : AppColors.mutedText,
              ),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.mine,
    required this.back,
    required this.owe,
    required this.categoryName,
    required this.payerName,
  });

  final Money mine;
  final Money back;
  final Money owe;
  final String? categoryName;
  final String payerName;

  @override
  Widget build(BuildContext context) {
    Widget part(Money amount, Color color, String text) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(amount.format(), style: baloo(34, 800, color: color)),
        ),
        Text(text, style: mukta(15, FontWeight.w400, color: AppColors.card)),
      ],
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: part(
                mine,
                AppColors.marigold,
                categoryName == null
                    ? 'counts in your budget'
                    : 'counts in your $categoryName budget',
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: owe.isZero
                  ? part(back, AppColors.pal, 'comes back to you')
                  : part(owe, AppColors.pal, 'you owe $payerName'),
            ),
          ],
        ),
      ),
    );
  }
}

/// For the Sort and payment screens: whether one of my payments can be split.
/// A waiting one, or one I already sorted from my bank SMS.
bool canSplit(MoneyTransaction tx) =>
    tx.type == TransactionType.expense &&
    !tx.isSharedWithFriends &&
    switch (tx.status) {
      TransactionStatus.pending => true,
      TransactionStatus.sorted => tx.source == TransactionSource.sms,
      TransactionStatus.ignored => false,
    };
