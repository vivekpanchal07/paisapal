import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/models.dart';

const _typeNames = {
  AccountType.bank: 'Bank',
  AccountType.card: 'Credit card',
  AccountType.wallet: 'Wallet',
  AccountType.cash: 'Cash',
};

/// "Bank ••4821", or just the type when the name already says the digits.
String accountKind(Account a) {
  final type = _typeNames[a.type]!;
  final digits = a.lastDigits;
  return digits == null || a.name.contains(digits) ? type : '$type ••$digits';
}

/// Bank SMS name an account by its last digits; wallets and cash have none.
bool _hasDigits(AccountType type) =>
    type == AccountType.bank || type == AccountType.card;

/// Design 42's sheet. Without [account]: a new one, returned. With it: change
/// its name and digits, or archive it.
Future<Account?> showAccountSheet(BuildContext context, {Account? account}) =>
    showModalBottomSheet<Account>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _AccountSheet(account: account),
      ),
    );

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet({this.account});

  final Account? account;

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  late final _name = TextEditingController(text: _editing?.name ?? '');
  late final _digits = TextEditingController(text: _editing?.lastDigits ?? '');
  late AccountType _type = _editing?.type ?? AccountType.bank;
  String? _problem;
  bool _busy = false;

  Account? get _editing => widget.account;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _digits]) {
      c.addListener(() => setState(() => _problem = null));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _digits.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final repo = ref.read(accountRepositoryProvider);
    final digits = _hasDigits(_type) ? _digits.text : null;
    final (:saved, :clash) = switch (_editing) {
      final a? => await repo.edit(a.id, name: name, lastDigits: digits),
      null => await repo.add(name: name, type: _type, lastDigits: digits),
    };
    if (!mounted) return;
    if (clash != null) {
      final sameName = clash.name.toLowerCase() == name.toLowerCase();
      setState(() {
        _busy = false;
        _problem =
            '${sameName ? 'There is already an account called ${clash.name}.' : '${clash.name} already has these digits.'}'
            ' ${clash.archived ? 'It is archived: you can bring it back.' : 'You can edit that one instead.'}';
      });
      return;
    }
    Navigator.pop(context, saved);
  }

  Future<void> _archive() async {
    await ref.read(accountRepositoryProvider).setArchived(_editing!.id, true);
    if (mounted) Navigator.pop(context);
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    required String hint,
    bool number = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: mukta(16, FontWeight.w600)),
      const SizedBox(height: 6),
      Semantics(
        label: label,
        child: TextField(
          controller: controller,
          keyboardType: number ? TextInputType.number : null,
          inputFormatters: [
            if (number) ...[
              FilteringTextInputFormatter.digitsOnly,
              // The last digits only, never a full account number.
              LengthLimitingTextInputFormatter(6),
            ] else
              LengthLimitingTextInputFormatter(40),
          ],
          textCapitalization: TextCapitalization.sentences,
          style: mukta(17, FontWeight.w600),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: mukta(17, FontWeight.w600, color: AppColors.mutedText),
            filled: true,
            fillColor: AppColors.ground,
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final a = _editing;
    // One account must be left to pay from.
    final onlyOne =
        (ref.watch(accountsProvider).value ?? const [])
            .where((x) => !x.archived)
            .length <=
        1;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              a == null ? 'Add account' : 'Edit ${a.name}',
              style: baloo(22, 700),
            ),
            const SizedBox(height: 12),
            if (a == null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final MapEntry(key: type, value: label)
                      in _typeNames.entries)
                    ChoiceChip(
                      label: Text(label),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                      labelStyle: mukta(15, FontWeight.w600),
                      selectedColor: AppColors.marigold,
                      backgroundColor: AppColors.soft,
                      side: BorderSide.none,
                      showCheckmark: false,
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            _field('Name', _name, hint: 'HDFC salary'),
            if (_hasDigits(_type)) ...[
              const SizedBox(height: 12),
              _field(
                'Last digits (optional)',
                _digits,
                hint: '4821',
                number: true,
              ),
              const SizedBox(height: 8),
              Text(
                'With the last digits, bank SMS for this account are matched '
                'to it.',
                style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
              ),
            ],
            if (_problem case final p?) ...[
              const SizedBox(height: 8),
              Text(p, style: mukta(15, FontWeight.w600, color: AppColors.rust)),
            ],
            const SizedBox(height: 14),
            InkButton(
              label: a == null ? 'Add account' : 'Save',
              onPressed: _busy || _name.text.trim().isEmpty ? null : _save,
            ),
            if (a != null && !onlyOne)
              TextButton(
                onPressed: _busy ? null : _archive,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.indigo,
                  minimumSize: const Size(48, 48),
                  textStyle: mukta(16, FontWeight.w600),
                ),
                child: const Text('Archive this account'),
              ),
          ],
        ),
      ),
    );
  }
}
