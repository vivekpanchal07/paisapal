import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/category_grid.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/segmented_choice.dart';
import '../../domain/models.dart';
import '../accounts/account_sheet.dart';
import '../categories/category_sheet.dart';

/// Design 43: an expense, money in or a transfer, typed in by hand. With
/// [existing] it changes that one instead, with Delete (design 30).
class AddPaymentScreen extends ConsumerStatefulWidget {
  const AddPaymentScreen({super.key, this.existing});

  final MoneyTransaction? existing;

  @override
  ConsumerState<AddPaymentScreen> createState() => _AddPaymentScreenState();
}

class _AddPaymentScreenState extends ConsumerState<AddPaymentScreen> {
  final _amount = TextEditingController();
  final _what = TextEditingController();
  late TransactionType _type = _existing?.type ?? TransactionType.expense;
  String? _categoryName;

  /// Local. Null: today, now.
  DateTime? _at;

  /// What was picked; until then a sensible account is shown.
  String? _account;
  String? _toAccount;
  bool _saving = false;

  MoneyTransaction? get _existing => widget.existing;
  bool get _isExpense => _type == TransactionType.expense;
  bool get _isTransfer => _type == TransactionType.transfer;

  @override
  void initState() {
    super.initState();
    if (_existing case final tx?) {
      final paise = tx.amount.paise % 100;
      _amount.text =
          '${tx.amount.paise ~/ 100}'
          '${paise == 0 ? '' : '.${paise.toString().padLeft(2, '0')}'}';
      _what.text = tx.merchant;
      _categoryName = tx.categoryName;
      _at = tx.occurredAt.toLocal();
      _account = tx.accountId;
      _toAccount = tx.toAccountId;
    }
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _what.dispose();
    super.dispose();
  }

  /// Back where it was opened from, or Home when opened on its own.
  void _leave() => context.canPop() ? context.pop() : context.go('/home');

  Money? get _parsedAmount {
    final money = Money.tryParse(_amount.text);
    return money == null || money.isZero ? null : money;
  }

  /// Expenses start from cash (bank payments come by SMS); money in and
  /// transfers start from a bank.
  Account? _from(List<Account> all) {
    final picked = all.where((a) => a.id == _account).firstOrNull;
    if (picked != null) return picked;
    final active = all.where((a) => !a.archived);
    final wanted = _isExpense ? AccountType.cash : AccountType.bank;
    return active.where((a) => a.type == wanted).firstOrNull ??
        active.firstOrNull;
  }

  Account? _to(List<Account> all, Account? from) =>
      all.where((a) => a.id == _toAccount && a.id != from?.id).firstOrNull ??
      all.where((a) => !a.archived && a.id != from?.id).firstOrNull;

  Future<void> _pickAccount(
    List<Account> all,
    Account? selected,
    ValueChanged<Account> onPicked, {
    String? except,
  }) async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _AccountList(
        accounts: [
          for (final a in all)
            if ((!a.archived || a.id == selected?.id) && a.id != except) a,
        ],
        selected: selected?.id,
      ),
    );
    if (!mounted) return;
    final account = picked == _addNew
        ? await showAccountSheet(context)
        : picked as Account?;
    if (account != null && mounted) setState(() => onPicked(account));
  }

  Future<void> _pickDate(DateTime now) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _at ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      if (_at != null && _sameDay(picked, _at!)) return;
      // Today keeps the current time. Other days are placed at midday.
      _at = _sameDay(picked, now)
          ? null
          : DateTime(picked.year, picked.month, picked.day, 12);
    });
  }

  String _dateLabel(DateTime now) {
    final at = _at ?? now;
    final day = shortDate(at);
    if (_sameDay(at, now)) return 'Today, $day';
    if (_sameDay(at, DateTime(now.year, now.month, now.day - 1))) {
      return 'Yesterday, $day';
    }
    return day;
  }

  /// The chosen category's id. One archived since keeps its place on an old
  /// payment.
  String? _categoryId(List<Category> categories) =>
      categories.where((c) => c.name == _categoryName).firstOrNull?.id ??
      (_categoryName != null && _categoryName == _existing?.categoryName
          ? _existing?.categoryId
          : null);

  Future<void> _save(Account from, Account? to, String? categoryId) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(transactionRepositoryProvider);
    final at = _at ?? ref.read(clockProvider)();
    final toId = _isTransfer ? to?.id : null;
    final tx = _existing;
    // A new category or name can't make it another payment, so only what is
    // matched on is checked again.
    final check =
        tx == null ||
        tx.amount != _parsedAmount ||
        tx.accountId != from.id ||
        tx.toAccountId != toId ||
        !tx.occurredAt.isAtSameMomentAs(at);
    final same = check
        ? await repo.alreadySaved(
            type: _type,
            amount: _parsedAmount!,
            accountId: from.id,
            toAccountId: toId,
            occurredAt: at,
            editing: tx?.id,
          )
        : null;
    if (!mounted) return;
    if (same != null) {
      final isSame = await _askSame(same);
      if (!mounted) return;
      if (isSame == null) return setState(() => _saving = false);
      if (isSame) {
        // It is already counted, so the typed one goes, or is not added.
        if (tx != null) await repo.deletePayment(tx.id);
        if (mounted) _leave();
        return;
      }
    }
    if (tx != null) {
      await repo.editPayment(
        tx.id,
        amount: _parsedAmount!,
        accountId: from.id,
        toAccountId: toId,
        categoryId: categoryId,
        whatFor: _what.text,
        occurredAt: at,
      );
    } else {
      await repo.addPayment(
        type: _type,
        amount: _parsedAmount!,
        accountId: from.id,
        toAccountId: toId,
        categoryId: categoryId,
        whatFor: _what.text,
        occurredAt: at,
      );
    }
    if (mounted) _leave();
  }

  /// Rule 4: this may be a payment that is already here. Null: back to the
  /// form.
  Future<bool?> _askSame(MoneyTransaction same) {
    final who = same.merchant.isEmpty
        ? ''
        : _type == TransactionType.income
        ? ' from ${same.merchant}'
        : ' at ${same.merchant}';
    final day = dayLabel(same.occurredAt, ref.read(clockProvider)());
    final source = same.source == TransactionSource.split
        ? 'a bill you added in a group'
        : 'your bank message';
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Same payment?', style: baloo(22, 700)),
              const SizedBox(height: 6),
              Text(
                '${same.amount.format()}$who, $day, is already here from '
                '$source. If it is the same one, '
                '${_existing == null ? 'nothing is added' : 'the one you typed in is removed'}'
                ', so it counts once.',
                style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
              ),
              const SizedBox(height: 14),
              InkButton(
                label: 'Same payment',
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 10),
              QuietButton(
                label: _existing == null
                    ? 'Different, add it'
                    : 'Different, save it',
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final tx = _existing!;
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
                'Delete ${tx.amount.format()}'
                '${tx.merchant.isEmpty ? '' : ' for ${tx.merchant}'}?',
                style: baloo(22, 700),
              ),
              const SizedBox(height: 6),
              Text(
                _isExpense
                    ? 'It comes off your ${tx.categoryName ?? ''} spending. '
                          "This can't be undone."
                    : "This can't be undone.",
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
    await ref.read(transactionRepositoryProvider).deletePayment(tx.id);
    if (mounted) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final now = ref.watch(clockProvider)();
    final from = _from(accounts);
    final to = _isTransfer ? _to(accounts, from) : null;
    final categoryId = _isExpense ? _categoryId(categories) : null;
    final canSave =
        _parsedAmount != null &&
        !_saving &&
        from != null &&
        (!_isExpense || categoryId != null) &&
        (!_isTransfer || to != null);
    final editing = _existing != null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              BackHeader(
                title: editing ? 'Edit payment' : 'Add payment',
                onBack: _leave,
              ),
              const SizedBox(height: 12),
              if (!editing) ...[
                SegmentedChoice<TransactionType>(
                  options: const [
                    (TransactionType.expense, 'Expense'),
                    (TransactionType.income, 'Money in'),
                    (TransactionType.transfer, 'Transfer'),
                  ],
                  selected: _type,
                  onSelected: (t) => setState(() {
                    _type = t;
                    _account = null;
                    _toAccount = null;
                    // A transfer is dated today.
                    if (t == TransactionType.transfer) _at = null;
                  }),
                ),
                const SizedBox(height: 16),
              ],
              Text('Amount in rupees', style: mukta(16, FontWeight.w600)),
              const SizedBox(height: 6),
              Semantics(
                label: 'Amount in rupees',
                child: TextField(
                  controller: _amount,
                  autofocus: !editing,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [_amountFormatter],
                  style: baloo(32, 800),
                  decoration: InputDecoration(
                    prefixText: '₹',
                    prefixStyle: baloo(32, 800),
                    hintText: '0',
                    hintStyle: baloo(32, 800, color: AppColors.line),
                    filled: true,
                    fillColor: AppColors.card,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _PickBox(
                      label: switch (_type) {
                        TransactionType.expense => 'Paid from',
                        TransactionType.income => 'Into',
                        TransactionType.transfer => 'From',
                      },
                      value: from?.name ?? 'Choose',
                      onTap: () =>
                          _pickAccount(accounts, from, (a) => _account = a.id),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _isTransfer
                        ? _PickBox(
                            label: 'To',
                            value: to?.name ?? 'Choose',
                            onTap: () => _pickAccount(
                              accounts,
                              to,
                              (a) => _toAccount = a.id,
                              except: from?.id,
                            ),
                          )
                        : _PickBox(
                            label: 'Date',
                            value: _dateLabel(now),
                            onTap: () => _pickDate(now),
                          ),
                  ),
                ],
              ),
              if (!_isTransfer) ...[
                const SizedBox(height: 16),
                LabelledField(
                  label: _isExpense ? 'What for' : 'Where from',
                  optional: true,
                  controller: _what,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ],
              if (_isExpense) ...[
                const SizedBox(height: 16),
                Text('Category', style: baloo(20, 700)),
                const SizedBox(height: 8),
                CategoryGrid(
                  names: [for (final c in categories) c.name],
                  selected: _categoryName,
                  onSelected: (name) => setState(() => _categoryName = name),
                  onNew: () async {
                    final name = await showCategorySheet(context);
                    if (name != null && mounted) {
                      setState(() => _categoryName = name);
                    }
                  },
                ),
              ],
              const SizedBox(height: 16),
              Text(switch (_type) {
                TransactionType.expense =>
                  'If your bank also sends an SMS for this, PaisaPal asks '
                      '"Same payment?" so it counts once.',
                TransactionType.income =>
                  'Money in never lowers your spending.',
                TransactionType.transfer =>
                  '${editing ? '' : 'Dated today. '}Moving money between '
                      'your own accounts is not spending.',
              }, style: mukta(14, FontWeight.w400, color: AppColors.mutedText)),
              const SizedBox(height: 20),
              PrimaryButton(
                label: editing ? 'Save changes' : 'Save',
                onPressed: canSave ? () => _save(from, to, categoryId) : null,
              ),
              if (editing)
                TextButton(
                  onPressed: _saving ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.rust,
                    minimumSize: const Size(48, 48),
                    textStyle: mukta(16, FontWeight.w600),
                  ),
                  child: Text(
                    _isExpense ? 'Delete this expense' : 'Delete this payment',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A label over a white box that opens a choice.
class _PickBox extends StatelessWidget {
  const _PickBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: mukta(16, FontWeight.w600)),
      const SizedBox(height: 6),
      Semantics(
        button: true,
        label: label,
        child: Material(
          color: AppColors.card,
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  child: Text(value, style: mukta(16, FontWeight.w600)),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

const _addNew = 'add';

/// Which account? Gives the [Account], or [_addNew].
class _AccountList extends StatelessWidget {
  const _AccountList({required this.accounts, required this.selected});

  final List<Account> accounts;
  final String? selected;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Which account?', style: baloo(22, 700)),
          const SizedBox(height: 8),
          for (final a in accounts)
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(a.name, style: mukta(17, FontWeight.w700)),
                subtitle: Text(
                  accountKind(a),
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
                trailing: a.id == selected
                    ? const Icon(Icons.check, color: AppColors.indigo)
                    : null,
                onTap: () => Navigator.pop(context, a),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, _addNew),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.indigo,
              minimumSize: const Size(48, 48),
              textStyle: mukta(16, FontWeight.w600),
            ),
            child: const Text('+ Add account'),
          ),
        ],
      ),
    ),
  );
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Up to 8 digits of rupees and 2 of paise. Anything else is refused.
final _amountFormatter = TextInputFormatter.withFunction(
  (old, next) =>
      RegExp(r'^\d{0,8}(\.\d{0,2})?$').hasMatch(next.text) ? next : old,
);
