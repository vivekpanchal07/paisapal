import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/models.dart';

/// Design 31's sheet. Without [category]: a new one, returned by name. With
/// it: rename (warning how many payments change) or archive.
Future<String?> showCategorySheet(BuildContext context, {Category? category}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _CategorySheet(category: category),
      ),
    );

class _CategorySheet extends ConsumerStatefulWidget {
  const _CategorySheet({this.category});

  final Category? category;

  @override
  ConsumerState<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<_CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  String? _problem;
  int? _count;
  bool _busy = false;

  Category? get _editing => widget.category;

  @override
  void initState() {
    super.initState();
    if (_editing case final c?) {
      ref
          .read(categoryRepositoryProvider)
          .paymentCount(c.id)
          .then((n) => mounted ? setState(() => _count = n) : null);
    }
    _name.addListener(() => setState(() => _problem = null));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final repo = ref.read(categoryRepositoryProvider);
    final ok = switch (_editing) {
      final c? => await repo.rename(c.id, name),
      null => await repo.add(name) != null,
    };
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _problem = 'There is already a category called $name.';
      });
      return;
    }
    Navigator.pop(context, name);
  }

  Future<void> _archive() async {
    await ref.read(categoryRepositoryProvider).setArchived(_editing!.id, true);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = _editing;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              c == null ? 'New category' : 'Rename ${c.name}',
              style: baloo(22, 700),
            ),
            const SizedBox(height: 12),
            Text('Name', style: mukta(16, FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              style: mukta(17, FontWeight.w600),
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                hintText: 'Gifts',
                hintStyle: mukta(
                  17,
                  FontWeight.w600,
                  color: AppColors.mutedText,
                ),
                filled: true,
                fillColor: AppColors.ground,
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_problem case final p?) ...[
              const SizedBox(height: 6),
              Text(p, style: mukta(15, FontWeight.w600, color: AppColors.rust)),
            ],
            if (c != null && _count != null) ...[
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xFFFFF3D6),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text.rich(
                    TextSpan(
                      style: mukta(15, FontWeight.w400),
                      children: [
                        const TextSpan(text: 'Renaming changes '),
                        TextSpan(
                          text:
                              '$_count ${_count == 1 ? 'payment' : 'payments'}',
                          style: mukta(15, FontWeight.w700),
                        ),
                        TextSpan(
                          text:
                              ' already in ${c.name}. Archiving keeps them as '
                              'they are.',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            ListenableBuilder(
              listenable: _name,
              builder: (context, _) => InkButton(
                label: c == null ? 'Add category' : 'Save name',
                onPressed: _busy || _name.text.trim().isEmpty ? null : _save,
              ),
            ),
            if (c != null)
              TextButton(
                onPressed: _busy ? null : _archive,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.indigo,
                  minimumSize: const Size(48, 48),
                  textStyle: mukta(16, FontWeight.w600),
                ),
                child: const Text('Archive this category'),
              ),
          ],
        ),
      ),
    );
  }
}
