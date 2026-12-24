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
import '../../domain/budget_math.dart';
import '../../domain/budgets.dart';

/// Edit budget: the monthly total, category limits and account amounts.
/// Layout agreed from the step 4 mockup.
class EditBudgetScreen extends ConsumerWidget {
  const EditBudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = monthKey(ref.watch(clockProvider)());
    final draft = ref.watch(budgetDraftProvider(month));
    return SafeArea(
      child: switch (draft) {
        AsyncData(:final value) => _Form(draft: value),
        AsyncError() => const Center(child: Text('Could not read the budget.')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.draft});

  final BudgetDraft draft;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final TextEditingController _total;
  late final Map<String, TextEditingController> _limits;
  late final Map<String, (TextEditingController, TextEditingController)>
  _accounts;
  bool _saving = false;

  static String _text(Money? m) =>
      m == null ? '' : m.format().replaceFirst('₹', '');

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    _total = _controller(_text(d.total));
    _limits = {for (final c in d.categories) c.id: _controller(_text(c.limit))};
    _accounts = {
      for (final a in d.accounts)
        a.id: (
          _controller(_text(a.amount)),
          _controller(a.keepAside.isZero ? '' : _text(a.keepAside)),
        ),
    };
  }

  TextEditingController _controller(String text) =>
      TextEditingController(text: text)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _total.dispose();
    for (final c in _limits.values) {
      c.dispose();
    }
    for (final (a, k) in _accounts.values) {
      a.dispose();
      k.dispose();
    }
    super.dispose();
  }

  static Money? _parse(TextEditingController c) =>
      c.text.trim().isEmpty ? null : Money.tryParse(c.text);

  /// Fields that hold something that is not an amount.
  bool get _hasBadInput {
    bool bad(TextEditingController c) =>
        c.text.trim().isNotEmpty && Money.tryParse(c.text) == null;
    return bad(_total) ||
        _limits.values.any(bad) ||
        _accounts.values.any((p) => bad(p.$1) || bad(p.$2));
  }

  /// Account ids whose kept-aside part is more than the amount.
  Set<String> get _keepTooBig => {
    for (final MapEntry(key: id, value: (a, k)) in _accounts.entries)
      if ((_parse(k) ?? Money.zero) > (_parse(a) ?? Money.zero) &&
          _parse(k) != null)
        id,
  };

  Future<void> _save() async {
    if (_saving || _hasBadInput || _keepTooBig.isNotEmpty) return;
    setState(() => _saving = true);
    await ref
        .read(budgetRepositoryProvider)
        .saveMonth(
          month: widget.draft.month,
          total: _parse(_total),
          categoryLimits: {
            for (final MapEntry(key: id, value: c) in _limits.entries)
              id: _parse(c),
          },
          accounts: {
            for (final MapEntry(key: id, value: (a, k)) in _accounts.entries)
              id: (amount: _parse(a), keepAside: _parse(k) ?? Money.zero),
          },
        );
    if (mounted) context.go('/budgets');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final total = _parse(_total);
    final sum = _limits.values.fold(
      Money.zero,
      (s, c) => s + (_parse(c) ?? Money.zero),
    );
    final keepTooBig = _keepTooBig;
    final canSave = !_saving && !_hasBadInput && keepTooBig.isEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Row(
          children: [
            Transform.translate(
              offset: const Offset(-10, 0),
              child: IconButton(
                tooltip: 'Back',
                onPressed: () => context.go('/budgets'),
                icon: const Icon(Icons.chevron_left, size: 32),
                color: AppColors.ink,
              ),
            ),
            Expanded(
              child: Text(
                '${monthNameOfKey(d.month)} budget',
                style: baloo(24, 700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Monthly total',
          style: mukta(16, FontWeight.w600, color: AppColors.mutedText),
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.all(Radius.circular(20)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: TextField(
              controller: _total,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_amountFormatter],
              style: baloo(48, 800).copyWith(letterSpacing: -1),
              decoration: InputDecoration(
                prefixText: '₹',
                prefixStyle: baloo(48, 800),
                hintText: '0',
                hintStyle: baloo(48, 800, color: AppColors.line),
                border: InputBorder.none,
                labelText: null,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'All your spending this month. Safe to spend today on Home comes '
          'from this.',
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
        const SizedBox(height: 18),
        Text('Categories', style: baloo(20, 700)),
        Text(
          'Leave one empty for no limit.',
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            children: [
              for (final (i, c) in d.categories.indexed)
                Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  decoration: BoxDecoration(
                    border: i == 0
                        ? null
                        : const Border(top: BorderSide(color: AppColors.line)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(c.name, style: mukta(17, FontWeight.w600)),
                      ),
                      SizedBox(
                        width: 140,
                        child: _AmountBox(
                          controller: _limits[c.id]!,
                          label: '${c.name} limit',
                          hint: 'No limit',
                          alignEnd: true,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (!sum.isZero) ...[
          const SizedBox(height: 8),
          Text(
            total == null
                ? 'Categories add up to ${sum.format()}.'
                : 'Categories add up to ${sum.format()} of ${total.format()}.',
            style: mukta(
              14,
              FontWeight.w400,
              color: total != null && sum > total
                  ? AppColors.rust
                  : AppColors.mutedText,
            ),
          ),
        ],
        if (d.accounts.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Accounts', style: baloo(20, 700)),
          Text(
            'What you can spend from each account this month, and what stays '
            'aside.',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
          for (final a in d.accounts) ...[
            const SizedBox(height: 8),
            _AccountFields(
              name: a.name,
              amount: _accounts[a.id]!.$1,
              keep: _accounts[a.id]!.$2,
              keepTooBig: keepTooBig.contains(a.id),
            ),
          ],
        ],
        const SizedBox(height: 18),
        if (_hasBadInput) ...[
          Text(
            'One of the amounts is not a number. Use digits, like 8000 or '
            '8,000.50.',
            style: mukta(14, FontWeight.w600, color: AppColors.rust),
          ),
          const SizedBox(height: 8),
        ],
        PrimaryButton(label: 'Save', onPressed: canSave ? _save : null),
        const SizedBox(height: 8),
        Text(
          'Next month starts with these amounts. You can change them any time.',
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
      ],
    );
  }
}

class _AccountFields extends StatelessWidget {
  const _AccountFields({
    required this.name,
    required this.amount,
    required this.keep,
    required this.keepTooBig,
  });

  final String name;
  final TextEditingController amount;
  final TextEditingController keep;
  final bool keepTooBig;

  @override
  Widget build(BuildContext context) {
    final a = Money.tryParse(amount.text);
    final k = keep.text.trim().isEmpty
        ? Money.zero
        : (Money.tryParse(keep.text) ?? Money.zero);
    // As in the design: the free amount is 16 semibold Indigo, "Not
    // tracked" is 14 regular Muted.
    final String status;
    final TextStyle statusStyle;
    if (keepTooBig) {
      status = 'Keep aside is more than the amount.';
      statusStyle = mukta(16, FontWeight.w600, color: AppColors.rust);
    } else if (a == null || a.isZero) {
      status = 'Not tracked. Add an amount to see what is free.';
      statusStyle = mukta(14, FontWeight.w400, color: AppColors.mutedText);
    } else {
      status = '${(a - k).format()} free to spend this month';
      statusStyle = mukta(16, FontWeight.w600, color: AppColors.indigo);
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: mukta(17, FontWeight.w700)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Labelled(
                  label: 'Amount for the month',
                  child: _AmountBox(
                    controller: amount,
                    label: '$name amount for the month',
                    hint: 'Not set',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Labelled(
                  label: 'Keep aside',
                  child: _AmountBox(
                    controller: keep,
                    label: '$name keep aside',
                    hint: '₹0',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(status, style: statusStyle),
        ],
      ),
    );
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

/// A Ground box for an amount, 48 dp tall.
class _AmountBox extends StatelessWidget {
  const _AmountBox({
    required this.controller,
    required this.label,
    required this.hint,
    this.alignEnd = false,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      textField: true,
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [_amountFormatter],
        textAlign: alignEnd ? TextAlign.end : TextAlign.start,
        style: mukta(17, FontWeight.w600),
        decoration: InputDecoration(
          prefixText: controller.text.isEmpty ? null : '₹',
          prefixStyle: mukta(17, FontWeight.w600),
          hintText: hint,
          hintStyle: mukta(17, FontWeight.w600, color: AppColors.mutedText),
          filled: true,
          fillColor: AppColors.ground,
          isDense: true,
          constraints: const BoxConstraints(minHeight: 48),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// Digits, commas and up to two decimal places.
final _amountFormatter = TextInputFormatter.withFunction(
  (old, next) =>
      RegExp(r'^[\d,]{0,12}(\.\d{0,2})?$').hasMatch(next.text) ? next : old,
);
