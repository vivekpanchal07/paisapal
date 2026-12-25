import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/shared.dart';

/// Design 13. Paying someone ([personId] is who I pay), or recording what
/// someone paid me. A UPI payment is recorded only when the user says it
/// went through (features.md).
class SettleUpScreen extends ConsumerStatefulWidget {
  const SettleUpScreen({
    super.key,
    required this.groupId,
    required this.personId,
  });

  final String groupId;
  final String personId;

  @override
  ConsumerState<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends ConsumerState<SettleUpScreen>
    with WidgetsBindingObserver {
  bool _waitingForUpi = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the UPI app: ask whether it went through.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingForUpi) {
      _waitingForUpi = false;
      _askDidItGoThrough();
    }
  }

  Transfer? _transferFor(GroupSummary s) {
    final me = myIdsIn(s.group, s.myId);
    return s.transfers
        .where(
          (t) =>
              (me.contains(t.from) && t.to == widget.personId) ||
              (me.contains(t.to) && t.from == widget.personId),
        )
        .firstOrNull;
  }

  Future<void> _record(Transfer t, SettleMethod method) async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref
        .read(sharedRepositoryProvider)
        .addSettlement(
          groupId: widget.groupId,
          from: t.from,
          to: t.to,
          amount: t.amount,
          method: method,
        );
    if (mounted) context.go(_back());
  }

  /// The group page, or the friend page for a one-to-one split.
  String _back() {
    final s = ref.read(groupSummaryProvider(widget.groupId)).value;
    return s == null
        ? '/split/group/${widget.groupId}'
        : groupHome(s.group, s.myId);
  }

  Future<void> _payByUpi(GroupSummary s, Transfer t) async {
    final upi = s.group.memberInfo[widget.personId]?.upiId;
    if (upi == null) return;
    _waitingForUpi = true;
    final opened = await ref
        .read(launchersProvider)
        .payByUpi(
          upiId: upi,
          name: s.group.nameOf(widget.personId),
          amount: t.amount,
          note: 'PaisaPal ${s.group.titleFor(s.myId)}',
        );
    if (!opened) {
      _waitingForUpi = false;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No UPI app opened.')));
      }
    }
  }

  Future<void> _askDidItGoThrough() async {
    final s = ref.read(groupSummaryProvider(widget.groupId)).value;
    final t = s == null ? null : _transferFor(s);
    if (t == null || !mounted) return;
    final name = s!.group.nameOf(widget.personId);
    final yes = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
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
                'Did ${t.amount.format()} to $name go through?',
                style: baloo(22, 700),
              ),
              const SizedBox(height: 6),
              Text(
                'You are back from your UPI app. PaisaPal only records it '
                'when you say so.',
                style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
              ),
              const SizedBox(height: 12),
              InkButton(
                label: 'Yes, it went through',
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 10),
              QuietButton(
                label: 'No, not paid',
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
    if (yes == true) await _record(t, SettleMethod.upi);
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(groupSummaryProvider(widget.groupId)).value;
    if (summary == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final t = _transferFor(summary);
    final name = summary.group.nameOf(widget.personId);
    final back = groupHome(summary.group, summary.myId);
    final place = summary.group.isDirect ? 'Just you two' : summary.group.name;
    final iPay =
        t != null && myIdsIn(summary.group, summary.myId).contains(t.from);
    final upi = summary.group.memberInfo[widget.personId]?.upiId;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: iPay ? 'Pay $name' : 'Record from $name',
            onBack: () => context.go(back),
          ),
          const SizedBox(height: 12),
          if (t == null)
            Text(
              summary.group.isDirect
                  ? 'You and $name are even in your one-to-one split.'
                  : 'You and $name are even in this group.',
              style: mukta(17, FontWeight.w400),
            )
          else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                t.amount.format(),
                style: baloo(60, 800).copyWith(height: 1, letterSpacing: -1.5),
              ),
            ),
            Text(
              iPay
                  ? '$place${upi == null ? '' : ' · to $upi'}'
                  : '$place · $name pays you',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 16),
            if (iPay) ...[
              if (upi != null)
                PrimaryButton(
                  label: 'Pay by UPI',
                  onPressed: _busy ? null : () => _payByUpi(summary, t),
                )
              else
                Text(
                  '$name has not added a UPI ID. Pay them your usual way, '
                  'then record it here.',
                  style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
                ),
              const SizedBox(height: 10),
              QuietButton(
                label: upi == null ? 'I paid them' : 'I paid in cash',
                // Paid outside the app: recorded as cash.
                onPressed: _busy ? null : () => _record(t, SettleMethod.cash),
              ),
            ] else ...[
              PrimaryButton(
                label: '$name paid me',
                onPressed: _busy ? null : () => _record(t, SettleMethod.cash),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Settling up is not spending, so it does not change your '
              'budget.',
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ],
      ),
    );
  }
}
