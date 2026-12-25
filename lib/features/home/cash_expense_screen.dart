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
import '../../core/widgets/segmented_choice.dart';
import '../../domain/models.dart';
import '../categories/category_sheet.dart';

enum _Day { today, yesterday, other }

/// Quick entry for money paid in cash, as agreed for step 2. With [existing]
/// it edits that cash expense instead (design 30), with Delete.
class CashExpenseScreen extends ConsumerStatefulWidget {
  const CashExpenseScreen({super.key, this.existing});

  final MoneyTransaction? existing;

  @override
  ConsumerState<CashExpenseScreen> createState() => _CashExpenseScreenState();
}

class _CashExpenseScreenState extends ConsumerState<CashExpenseScreen> {
  final _amount = TextEditingController();
  final _whatFor = TextEditingController();
  String? _categoryName;
  _Day _day = _Day.today;
  DateTime? _otherDate;
  bool _saving = false;

  MoneyTransaction? get _existing => widget.existing;

  @override
  void initState() {
    super.initState();
    if (_existing case final tx?) {
      final rupees = tx.amount.paise ~/ 100;
      final paise = tx.amount.paise % 100;
      _amount.text = paise == 0
          ? '$rupees'
          : '$rupees.${paise.toString().padLeft(2, '0')}';
      _whatFor.text = tx.merchant;
      _categoryName = tx.categoryName;
      final now = ref.read(clockProvider)();
      final at = tx.occurredAt.toLocal();
      final today = DateTime(now.year, now.month, now.day);
      final day = DateTime(at.year, at.month, at.day);
      if (day == today) {
        _day = _Day.today;
      } else if (day == today.subtract(const Duration(days: 1))) {
        _day = _Day.yesterday;
      } else {
        _day = _Day.other;
        _otherDate = day;
      }
    }
    _amount.addListener(() => setState(() {}));
  }

  /// Back where it was opened from, or Home when opened on its own.
  void _leave() => context.canPop() ? context.pop() : context.go('/home');

  Future<void> _newCategory() async {
    final name = await showCategorySheet(context);
    if (name != null && mounted) setState(() => _categoryName = name);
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
                'It comes off your ${tx.categoryName ?? ''} spending. This '
                "can't be undone.",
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
    await ref.read(transactionRepositoryProvider).deleteCashExpense(tx.id);
    if (mounted) _leave();
  }

  @override
  void dispose() {
    _amount.dispose();
    _whatFor.dispose();
    super.dispose();
  }

  Money? get _parsedAmount {
    final money = Money.tryParse(_amount.text);
    return money == null || money.isZero ? null : money;
  }

  /// Today keeps the current time. Other days are placed at midday.
  DateTime _occurredAt(DateTime now) => switch (_day) {
    _Day.today => now,
    _Day.yesterday => DateTime(now.year, now.month, now.day - 1, 12),
    _Day.other => DateTime(
      _otherDate!.year,
      _otherDate!.month,
      _otherDate!.day,
      12,
    ),
  };

  Future<void> _pickDate() async {
    final now = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _otherDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (picked != null) {
      setState(() {
        _day = _Day.other;
        _otherDate = picked;
      });
    }
  }

  Future<void> _save() async {
    final amount = _parsedAmount;
    final categories = ref.read(categoriesProvider).value ?? const [];
    final category = categories.where((c) => c.name == _categoryName);
    if (amount == null || category.isEmpty || _saving) return;

    setState(() => _saving = true);
    final repo = ref.read(transactionRepositoryProvider);
    final now = ref.read(clockProvider)();
    if (_existing case final tx?) {
      // Keep the time of day when the day itself did not change.
      final at = _day == _Day.today && _sameDay(tx.occurredAt.toLocal(), now)
          ? tx.occurredAt
          : _occurredAt(now);
      await repo.editCashExpense(
        tx.id,
        amount: amount,
        whatFor: _whatFor.text,
        occurredAt: at,
        categoryId: category.first.id,
      );
    } else {
      await repo.addCashExpense(
        amount: amount,
        categoryId: category.first.id,
        whatFor: _whatFor.text,
        occurredAt: _occurredAt(now),
      );
    }
    if (mounted) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final canSave = _parsedAmount != null && _categoryName != null && !_saving;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  Transform.translate(
                    offset: const Offset(-10, 0),
                    child: IconButton(
                      tooltip: 'Back',
                      onPressed: _leave,
                      icon: const Icon(Icons.chevron_left, size: 32),
                      color: AppColors.ink,
                    ),
                  ),
                  Expanded(child: Text('Cash expense', style: baloo(24, 700))),
                ],
              ),
              const SizedBox(height: 8),
              Semantics(
                label: 'Amount in rupees',
                child: TextField(
                  controller: _amount,
                  autofocus: _existing == null,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [_amountFormatter],
                  style: baloo(
                    60,
                    800,
                  ).copyWith(height: 1.1, letterSpacing: -1.5),
                  decoration: InputDecoration(
                    prefixText: '₹',
                    prefixStyle: baloo(60, 800),
                    hintText: '0',
                    hintStyle: baloo(60, 800, color: AppColors.line),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _whatFor,
                textCapitalization: TextCapitalization.sentences,
                style: mukta(16, FontWeight.w400),
                decoration: const InputDecoration(
                  hintText: 'What for (optional)',
                  filled: true,
                  fillColor: AppColors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Which category?', style: baloo(24, 700)),
              const SizedBox(height: 12),
              CategoryGrid(
                names: [for (final c in categories) c.name],
                selected: _categoryName,
                onSelected: (name) => setState(() => _categoryName = name),
                onNew: _newCategory,
              ),
              const SizedBox(height: 20),
              Text('When', style: mukta(17, FontWeight.w700)),
              const SizedBox(height: 8),
              SegmentedChoice<_Day>(
                options: [
                  (_Day.today, 'Today'),
                  (_Day.yesterday, 'Yesterday'),
                  (
                    _Day.other,
                    _day == _Day.other && _otherDate != null
                        ? shortDate(_otherDate!)
                        : 'Pick a date',
                  ),
                ],
                selected: _day,
                onSelected: (day) {
                  if (day == _Day.other) {
                    _pickDate();
                  } else {
                    setState(() => _day = day);
                  }
                },
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: _existing == null ? 'Save' : 'Save changes',
                onPressed: canSave ? _save : null,
              ),
              if (_existing != null)
                TextButton(
                  onPressed: _saving ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.rust,
                    minimumSize: const Size(48, 48),
                    textStyle: mukta(16, FontWeight.w600),
                  ),
                  child: const Text('Delete this expense'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Up to 8 digits of rupees and 2 of paise. Anything else is refused.
final _amountFormatter = TextInputFormatter.withFunction(
  (old, next) =>
      RegExp(r'^\d{0,8}(\.\d{0,2})?$').hasMatch(next.text) ? next : old,
);
