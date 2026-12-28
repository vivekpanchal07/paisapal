import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../domain/bank_mail.dart';

class GmailSettingsFile implements GmailSettingsStore {
  const GmailSettingsFile();

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/gmail.json');

  @override
  Future<GmailSettings> load() async {
    try {
      final map = jsonDecode(await (await _file()).readAsString()) as Map;
      return GmailSettings(
        on: map['on'] == true,
        startedAt: DateTime.tryParse('${map['startedAt']}')?.toUtc(),
        checkedTo: DateTime.tryParse('${map['checkedTo']}')?.toUtc(),
        off: {...(map['off'] as List).cast<String>()},
      );
    } catch (_) {
      // Not there yet, or damaged: off until turned on again.
      return const GmailSettings();
    }
  }

  @override
  Future<void> save(GmailSettings s) async => (await _file()).writeAsString(
    jsonEncode({
      'on': s.on,
      'startedAt': s.startedAt?.toIso8601String(),
      'checkedTo': s.checkedTo?.toIso8601String(),
      'off': s.off.toList(),
    }),
    flush: true,
  );
}
