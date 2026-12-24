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

enum _Day { today, yesterday, other }

/// Quick entry for money paid in cash. Not in the designs yet; follows the
/// layout agreed for step 2.
class CashExpenseScreen extends ConsumerStatefulWidget {
  const CashExpenseScreen({super.key});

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

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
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
    await ref
        .read(transactionRepositoryProvider)
        .addCashExpense(
          amount: amount,
          categoryId: category.first.id,
          whatFor: _whatFor.text,
          occurredAt: _occurredAt(ref.read(clockProvider)()),
        );
    if (mounted) context.pop();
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
                      onPressed: () => context.pop(),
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
                  autofocus: true,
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
              PrimaryButton(label: 'Save', onPressed: canSave ? _save : null),
            ],
          ),
        ),
      ),
    );
  }
}

/// Up to 8 digits of rupees and 2 of paise. Anything else is refused.
final _amountFormatter = TextInputFormatter.withFunction(
  (old, next) =>
      RegExp(r'^\d{0,8}(\.\d{0,2})?$').hasMatch(next.text) ? next : old,
);
