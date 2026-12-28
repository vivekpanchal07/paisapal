import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/app_lock_providers.dart';
import '../../app/backup_providers.dart';
import '../../app/gmail_providers.dart';
import '../../app/providers.dart';
import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../platform/app_info.dart';

/// Design 14: you, the Drive backup, the backup file, phone settings. Design
/// 28 adds About.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) _say('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backUp() => _run(() async {
    await ref.read(backupRepositoryProvider).backUpNow();
    ref.invalidate(lastBackupProvider);
    if (mounted) _say('Backed up to your Google Drive.');
  });

  Future<String?> _askPassword({required bool confirm}) => showDialog<String>(
    context: context,
    builder: (context) => _PasswordDialog(confirm: confirm),
  );

  Future<void> _export() async {
    final password = await _askPassword(confirm: true);
    if (password == null) return;
    await _run(() async {
      final bytes = await ref
          .read(backupRepositoryProvider)
          .exportFile(password);
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final file = File('${dir.path}/paisapal-backup-$stamp.ppbackup');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'PaisaPal backup'),
      );
    });
  }

  /// Design 36's sheet: pick the payments, make the file, share it.
  Future<void> _exportExcel() async {
    final range = await showModalBottomSheet<DateTimeRange>(
      context: context,
      // Taller than half the screen; it scrolls on small phones.
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _ExcelSheet(),
    );
    if (range == null) return;
    await _run(() async {
      final bytes = await ref.read(excelExportProvider)(range.start, range.end);
      final dir = await getTemporaryDirectory();
      String day(DateTime d) => d.toIso8601String().substring(0, 10);
      final file = File(
        '${dir.path}/paisapal-${day(range.start)}-to-${day(range.end)}.xlsx',
      );
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          text: 'PaisaPal payments',
        ),
      );
    });
  }

  Future<void> _import() async {
    final picked = await FilePicker.pickFiles();
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !mounted) return;
    final Uint8List bytes = await File(path).readAsBytes();
    if (!mounted) return;
    final password = await _askPassword(confirm: false);
    if (password == null || !mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace what is on this phone?'),
        content: const Text(
          'Your payments, categories, budgets and rules on this phone are '
          'replaced by the ones in the file.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _run(() async {
      final db = await ref
          .read(backupRepositoryProvider)
          .openFile(bytes, password);
      await ref.read(restoreProvider)(db);
      if (mounted) {
        _say('Backup restored.');
        context.go('/home');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider).value;
    final last = ref.watch(lastBackupProvider).value;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(title: 'Settings', onBack: () => context.pop()),
            const SizedBox(height: 12),
            Text('You', style: baloo(20, 700)),
            const SizedBox(height: 8),
            AppCard(
              child: user == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Not signed in. Sign in on the Split tab to share '
                          'bills and back up to Google Drive.',
                          style: mukta(16, FontWeight.w400),
                        ),
                        const SizedBox(height: 10),
                        QuietButton(
                          label: 'Go to Split',
                          onPressed: () => context.go('/split'),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile?.name ?? user.displayName ?? '',
                                    style: mukta(17, FontWeight.w700),
                                  ),
                                  Text(
                                    [
                                      user.email,
                                      if (profile?.upiId case final u?)
                                        'UPI $u',
                                    ].join(' · '),
                                    style: mukta(
                                      14,
                                      FontWeight.w400,
                                      color: AppColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.go('/split/details'),
                              child: const Text('Edit'),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Signed in with Google',
                                style: mukta(16, FontWeight.w400),
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                await ref
                                    .read(authRepositoryProvider)
                                    .signOut();
                              },
                              child: const Text('Sign out'),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            if (user != null) ...[
              const SizedBox(height: 18),
              Text('Backup', style: baloo(20, 700)),
              const SizedBox(height: 8),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.cloud_done_outlined,
                          color: AppColors.indigo,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                last == null
                                    ? 'Not backed up yet'
                                    : 'Backed up ${dayLabel(last, DateTime.now())}, '
                                          '${clockTime(last)}',
                                style: mukta(17, FontWeight.w700),
                              ),
                              Text(
                                'To your own Google Drive, locked so only you '
                                'can open it. Once a day while you use the '
                                'app.',
                                style: mukta(
                                  16,
                                  FontWeight.w400,
                                  color: AppColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    QuietButton(
                      label: _busy ? 'Working…' : 'Back up now',
                      onPressed: _busy ? null : _backUp,
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => context.push('/restore'),
                      child: const Text('Restore from Drive'),
                    ),
                    Text(
                      'Bank messages, your payments, categories, budgets and '
                      'rules. Groups and splits are kept with your account '
                      'anyway.',
                      style: mukta(
                        14,
                        FontWeight.w400,
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text('Backup file', style: baloo(20, 700)),
            const SizedBox(height: 8),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'For phones not signed in, or to keep a copy yourself. '
                    'You choose a password; without it the file cannot be '
                    'opened.',
                    style: mukta(16, FontWeight.w400),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: QuietButton(
                          label: 'Export file',
                          onPressed: _busy ? null : _export,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: QuietButton(
                          label: 'Import file',
                          onPressed: _busy ? null : _import,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Design 36.
            Text('Privacy', style: baloo(20, 700)),
            const SizedBox(height: 8),
            const _AppLockCard(),
            const _FindMeCard(),
            const SizedBox(height: 18),
            Text('Excel', style: baloo(20, 700)),
            const SizedBox(height: 8),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Your payments as an Excel file, to keep or open on a '
                    'computer.',
                    style: mukta(16, FontWeight.w400),
                  ),
                  const SizedBox(height: 10),
                  QuietButton(
                    label: 'Export to Excel',
                    onPressed: _busy ? null : _exportExcel,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Design 46.
            Text('Where payments come from', style: baloo(20, 700)),
            const SizedBox(height: 8),
            const _SourcesCard(),
            const SizedBox(height: 18),
            Text('Accounts', style: baloo(20, 700)),
            const SizedBox(height: 8),
            AppCard(
              child: InkWell(
                onTap: () => context.push('/accounts'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add, rename or archive accounts',
                          style: mukta(16, FontWeight.w400),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.mutedText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Categories', style: baloo(20, 700)),
            const SizedBox(height: 8),
            AppCard(
              child: InkWell(
                onTap: () => context.push('/categories'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add, rename or archive categories',
                          style: mukta(16, FontWeight.w400),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.mutedText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Phone', style: baloo(20, 700)),
            const SizedBox(height: 8),
            AppCard(
              child: InkWell(
                onTap: () => context.push('/setup'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Permissions and phone settings',
                          style: mukta(16, FontWeight.w400),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.mutedText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            // Design 28.
            Text('About', style: baloo(20, 700)),
            const SizedBox(height: 8),
            const _About(),
            const SizedBox(height: 18),
            Text(
              'Bank messages are read on this phone and never uploaded. Only '
              'bills you split are shared.',
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}

/// Designs 46 and 50: bank SMS, other apps' notifications and Gmail, and
/// whether each is on.
class _SourcesCard extends ConsumerStatefulWidget {
  const _SourcesCard();

  @override
  ConsumerState<_SourcesCard> createState() => _SourcesCardState();
}

class _SourcesCardState extends ConsumerState<_SourcesCard> {
  late final _lifecycle = AppLifecycleListener(onResume: _check);

  @override
  void initState() {
    super.initState();
    _lifecycle;
    // Not during a build.
    Future.microtask(_check);
  }

  void _check() {
    if (!mounted) return;
    ref
      ..invalidate(permissionStateProvider)
      ..invalidate(notificationAccessProvider);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Widget _row(String title, String about, String state, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: mukta(17, FontWeight.w700)),
                    Text(
                      about,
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
                state,
                style: mukta(
                  16,
                  FontWeight.w700,
                  color: state == 'Set up' ? AppColors.indigo : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    String word(bool? on) => switch (on) {
      true => 'On',
      false => 'Set up',
      null => '',
    };
    return AppCard(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            _row(
              'Bank SMS',
              'Reads new bank messages on this phone.',
              word(ref.watch(permissionStateProvider).value?.smsGranted),
              () => context.push('/setup'),
            ),
            const Divider(height: 17),
            _row(
              'App notifications',
              'For payments your bank sends no SMS about.',
              word(ref.watch(notificationAccessProvider).value),
              () => context.push('/app-notifications'),
            ),
            const Divider(height: 17),
            _row(
              'Gmail',
              'Payment emails from your bank.',
              word(ref.watch(gmailProvider).value?.settings.on),
              () => context.push('/gmail'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Design 36: the App lock switch. Turning it on asks the phone first.
class _AppLockCard extends ConsumerWidget {
  const _AppLockCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(appLockProvider);
    return AppCard(
      // Its own surface, so the tap ripple shows on the white card.
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: lock.enabled,
          activeTrackColor: AppColors.ink,
          title: Text('App lock', style: mukta(17, FontWeight.w700)),
          subtitle: Text(
            'Fingerprint, face or phone PIN when you open PaisaPal, and after '
            '1 minute away.',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
          onChanged: (on) async {
            final result = await ref
                .read(appLockProvider.notifier)
                .setEnabled(on);
            if (!context.mounted) return;
            final message = switch (result) {
              LockChange.done => null,
              LockChange.noScreenLock =>
                'Set a screen lock on your phone first (Settings › Security).',
              LockChange.cancelled => 'App lock stays off.',
            };
            if (message != null) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(message)));
            }
          },
        ),
      ),
    );
  }
}

/// Design 41: whether someone who types my exact email sees my name. Only
/// signed in, as there is nothing to find before that.
class _FindMeCard extends ConsumerStatefulWidget {
  const _FindMeCard();

  @override
  ConsumerState<_FindMeCard> createState() => _FindMeCardState();
}

class _FindMeCardState extends ConsumerState<_FindMeCard> {
  /// The new value while it is being saved.
  bool? _saving;

  Future<void> _set(bool on) async {
    setState(() => _saving = on);
    try {
      await ref.read(profileRepositoryProvider).setFindable(on);
      ref.invalidate(profileProvider);
      await ref.read(profileProvider.future);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not change this. Check the internet connection and try '
              'again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider).value;
    if (user == null || profile == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AppCard(
        child: Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _saving ?? profile.findable,
            activeTrackColor: AppColors.ink,
            title: Text(
              'Friends can find me',
              style: mukta(17, FontWeight.w700),
            ),
            subtitle: Text(
              'Someone signed in who types your exact email sees your name. '
              'Nobody can browse or search for people.',
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
            onChanged: _saving != null ? null : _set,
          ),
        ),
      ),
    );
  }
}

enum _Range { thisMonth, lastMonth, thisYear, pick }

class _ExcelSheet extends StatefulWidget {
  const _ExcelSheet();

  @override
  State<_ExcelSheet> createState() => _ExcelSheetState();
}

class _ExcelSheetState extends State<_ExcelSheet> {
  _Range _range = _Range.thisMonth;
  DateTimeRange? _picked;

  static String _month(DateTime d) =>
      '${monthNameOfKey('${d.year}-${d.month.toString().padLeft(2, '0')}')} '
      '${d.year}';

  DateTimeRange? _chosen(DateTime now) => switch (_range) {
    _Range.thisMonth => DateTimeRange(
      start: DateTime(now.year, now.month),
      end: now,
    ),
    _Range.lastMonth => DateTimeRange(
      start: DateTime(now.year, now.month - 1),
      end: DateTime(now.year, now.month, 0),
    ),
    _Range.thisYear => DateTimeRange(start: DateTime(now.year), end: now),
    _Range.pick => _picked,
  };

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _picked,
    );
    if (picked != null) {
      setState(() {
        _range = _Range.pick;
        _picked = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final chosen = _chosen(now);
    Widget chip(_Range r, String label, {VoidCallback? onTap}) => ChoiceChip(
      label: Text(label),
      selected: _range == r,
      onSelected: (_) => onTap != null ? onTap() : setState(() => _range = r),
      labelStyle: mukta(15, FontWeight.w600),
      selectedColor: AppColors.marigold,
      backgroundColor: AppColors.soft,
      side: BorderSide.none,
      showCheckmark: false,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Export to Excel', style: baloo(22, 700)),
            const SizedBox(height: 10),
            Text('Which payments?', style: mukta(16, FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                chip(_Range.thisMonth, _month(now)),
                chip(
                  _Range.lastMonth,
                  _month(DateTime(now.year, now.month - 1)),
                ),
                chip(_Range.thisYear, 'This year'),
                chip(
                  _Range.pick,
                  _picked == null
                      ? 'Pick dates'
                      : '${shortDate(_picked!.start)} – ${shortDate(_picked!.end)}',
                  onTap: _pick,
                ),
              ],
            ),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.ground,
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text.rich(
                  TextSpan(
                    style: mukta(15, FontWeight.w400),
                    children: [
                      TextSpan(
                        text: 'In the file: ',
                        style: mukta(15, FontWeight.w700),
                      ),
                      const TextSpan(
                        text:
                            'date, what, category, amount, your share, '
                            'account (last 4 digits), type and note. A second '
                            'sheet adds up each category.\n',
                      ),
                      TextSpan(
                        text: 'Bank messages are never put in it.',
                        style: mukta(
                          15,
                          FontWeight.w400,
                          color: AppColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            InkButton(
              label: 'Make file and share',
              onPressed: chosen == null
                  ? null
                  : () => Navigator.pop(context, chosen),
            ),
            const SizedBox(height: 8),
            Text(
              'It leaves your phone only where you send it.',
              textAlign: TextAlign.center,
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}

/// Design 28: the real logo, name, version and what happens to your data.
class _About extends ConsumerWidget {
  const _About();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value ?? '';
    Widget fact(String label, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: mukta(15, FontWeight.w400, color: AppColors.mutedText),
            ),
          ),
          Expanded(child: Text(text, style: mukta(15, FontWeight.w400))),
        ],
      ),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(16)),
                child: Image.asset(
                  'assets/icon/icon.png',
                  width: 56,
                  height: 56,
                  semanticLabel: 'PaisaPal logo',
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PaisaPal',
                      style: baloo(22, 800).copyWith(height: 1.1),
                    ),
                    Text(
                      version,
                      style: mukta(
                        16,
                        FontWeight.w400,
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Track spending from your bank SMS, keep to a budget, and split '
            'bills with friends.',
            style: mukta(16, FontWeight.w400),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          fact(
            'Your data',
            'Bank messages and your payments stay on this phone. Only bills '
                'you split are shared.',
          ),
          fact('Backups', 'Go to your own Google Drive, locked.'),
          fact(
            'Updates',
            'Install the new APK over this one. Your data stays.',
          ),
        ],
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.confirm});

  /// Ask twice: when making a file.
  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _one = TextEditingController();
  final _two = TextEditingController();

  @override
  void dispose() {
    _one.dispose();
    _two.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_one, _two]),
      builder: (context, _) {
        final tooShort = _one.text.length < 8;
        final differ = widget.confirm && _one.text != _two.text;
        return AlertDialog(
          title: Text(widget.confirm ? 'Choose a password' : 'Backup password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _one,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              if (widget.confirm)
                TextField(
                  controller: _two,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Same again'),
                ),
              const SizedBox(height: 8),
              Text(
                widget.confirm
                    ? 'At least 8 characters. Keep it safe: without it the '
                          'file cannot be opened.'
                    : 'The password chosen when the file was made.',
                style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed:
                  (widget.confirm && (tooShort || differ)) || _one.text.isEmpty
                  ? null
                  : () => Navigator.pop(context, _one.text),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }
}
