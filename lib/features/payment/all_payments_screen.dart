import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/models.dart';
import '../../domain/payment_search.dart';

/// Design 45: every sorted payment by day, with search and filters.
class AllPaymentsScreen extends ConsumerStatefulWidget {
  const AllPaymentsScreen({super.key});

  @override
  ConsumerState<AllPaymentsScreen> createState() => _AllPaymentsScreenState();
}

class _AllPaymentsScreenState extends ConsumerState<AllPaymentsScreen> {
  final _search = TextEditingController();
  DateTimeRange? _dates;
  String? _categoryId;
  String? _accountId;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clear() {
    _search.clear();
    setState(() {
      _dates = null;
      _categoryId = null;
      _accountId = null;
    });
  }

  Future<void> _pickDates(DateTime now) async {
    FocusScope.of(context).unfocus();
    final picked = await _choose<Object>('Which dates?', _dates ?? _any, [
      (_any, 'Any date'),
      (
        DateTimeRange(
          start: DateTime(now.year, now.month),
          end: DateTime(now.year, now.month + 1, 0),
        ),
        'This month',
      ),
      (
        DateTimeRange(
          start: DateTime(now.year, now.month - 1),
          end: DateTime(now.year, now.month, 0),
        ),
        'Last month',
      ),
      (
        DateTimeRange(
          start: DateTime(now.year),
          end: DateTime(now.year, 12, 31),
        ),
        'This year',
      ),
      (_other, 'Pick dates'),
    ]);
    if (picked == null || !mounted) return;
    if (picked is DateTimeRange) {
      setState(() => _dates = picked);
    } else if (picked == _any) {
      setState(() => _dates = null);
    } else {
      final first = DateTime(now.year - 5);
      final today = DateTime(now.year, now.month, now.day);
      final current = _dates;
      final range = await showDateRangePicker(
        context: context,
        firstDate: first,
        lastDate: today,
        initialDateRange: current == null || current.end.isAfter(today)
            ? null
            : current,
      );
      if (range != null && mounted) setState(() => _dates = range);
    }
  }

  Future<void> _pickCategory(List<Category> all) async {
    FocusScope.of(context).unfocus();
    final id = await _choose('Which category?', _categoryId ?? _any, [
      (_any, 'Any category'),
      for (final c in all) (c.id, c.name),
    ]);
    if (id != null && mounted) {
      setState(() => _categoryId = id == _any ? null : id);
    }
  }

  Future<void> _pickAccount(List<Account> all) async {
    FocusScope.of(context).unfocus();
    final id = await _choose('Which account?', _accountId ?? _any, [
      (_any, 'Any account'),
      for (final a in all) (a.id, a.name),
    ]);
    if (id != null && mounted) {
      setState(() => _accountId = id == _any ? null : id);
    }
  }

  static const _any = 'any';
  static const _other = 'other';

  Future<T?> _choose<T extends Object>(
    String title,
    T selected,
    List<(T, String)> options,
  ) => showModalBottomSheet<T>(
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
            Text(title, style: baloo(22, 700)),
            const SizedBox(height: 8),
            for (final (value, label) in options)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label, style: mukta(17, FontWeight.w600)),
                  trailing: value == selected
                      ? const Icon(Icons.check, color: AppColors.indigo)
                      : null,
                  onTap: () => Navigator.pop(context, value),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final loaded = ref.watch(allPaymentsProvider);
    final all = loaded.value ?? const <MoneyTransaction>[];
    final categories = ref.watch(allCategoriesProvider).value ?? const [];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};

    final filter = PaymentFilter(
      text: _search.text,
      from: _dates?.start,
      to: _dates?.end,
      categoryId: _categoryId,
      accountId: _accountId,
    );
    final shown = findPayments(all, filter, names);
    final days = byDay(shown);
    final count = shown.length;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverList.list(
                children: [
                  BackHeader(
                    title: 'All payments',
                    onBack: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    label: 'Search payments',
                    child: TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      style: mukta(17, FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: 'Search a shop or note',
                        hintStyle: mukta(
                          17,
                          FontWeight.w600,
                          color: AppColors.mutedText,
                        ),
                        filled: true,
                        fillColor: AppColors.card,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: _search.clear,
                                icon: const Icon(
                                  Icons.close,
                                  color: AppColors.mutedText,
                                ),
                              ),
                        border: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Chip(
                        label: switch (_dates) {
                          final d? => rangeLabel(d.start, d.end, now),
                          null => 'Any date',
                        },
                        on: _dates != null,
                        onTap: () => _pickDates(now),
                      ),
                      _Chip(
                        label:
                            categories
                                .where((c) => c.id == _categoryId)
                                .firstOrNull
                                ?.name ??
                            'Any category',
                        on: _categoryId != null,
                        onTap: () => _pickCategory(categories),
                      ),
                      _Chip(
                        label: names[_accountId] ?? 'Any account',
                        on: _accountId != null,
                        onTap: () => _pickAccount(accounts),
                      ),
                    ],
                  ),
                  if (loaded.hasValue) ...[
                    const SizedBox(height: 14),
                    if (shown.isNotEmpty)
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                            '$count ${count == 1 ? 'payment' : 'payments'}',
                            style: mukta(15, FontWeight.w700),
                          ),
                          Text.rich(
                            TextSpan(
                              text: 'Your spending ',
                              style: mukta(15, FontWeight.w400),
                              children: [
                                TextSpan(
                                  text: spendingOf(shown).format(),
                                  style: mukta(15, FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      Text(
                        filter.isEmpty
                            ? 'Nothing yet. Sorted payments and ones you add '
                                  'show up here.'
                            : 'No payments match.',
                        style: mukta(
                          16,
                          FontWeight.w400,
                          color: AppColors.mutedText,
                        ),
                      ),
                      if (!filter.isEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: _clear,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.indigo,
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              textStyle: mukta(16, FontWeight.w600),
                            ),
                            child: const Text('Show all payments'),
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              sliver: SliverList.builder(
                itemCount: days.length,
                itemBuilder: (context, i) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
                      child: Text(
                        dayHeading(days[i].day, now),
                        style: mukta(
                          15,
                          FontWeight.w600,
                          color: AppColors.mutedText,
                        ),
                      ),
                    ),
                    AppCard(
                      child: Column(
                        children: [
                          for (final (j, tx) in days[i].payments.indexed)
                            _Row(tx: tx, names: names, first: j == 0),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: Material(
      color: on ? AppColors.marigold : AppColors.soft,
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(label, style: mukta(15, FontWeight.w600)),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.tx, required this.names, required this.first});

  final MoneyTransaction tx;
  final Map<String, String> names;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final transfer = tx.type == TransactionType.transfer;
    final income = tx.type == TransactionType.income;
    final what = [
      if (transfer)
        'Not spending'
      else if (income)
        'Money in'
      else
        tx.categoryName ?? 'No category',
      if (tx.isRefund) 'refund',
      ?names[tx.accountId],
      if (tx.isShared) 'your share of ${tx.amount.format()}',
    ].join(' · ');
    final amount = transfer
        ? tx.amount.format()
        : income
        ? '+${tx.amount.format()}'
        : tx.myShare.isNegative
        ? '+${tx.myShare.abs().format()}'
        : tx.myShare.format();

    // Tap to change it (designs 29, 30 and 43).
    return InkWell(
      onTap: () => context.push('/payment/${tx.id}'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: first
              ? null
              : const Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    paymentTitle(tx, names),
                    style: mukta(17, FontWeight.w700),
                  ),
                  Text(
                    what,
                    style: mukta(
                      14,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amount,
              style: mukta(
                17,
                FontWeight.w700,
                color: transfer ? AppColors.mutedText : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
