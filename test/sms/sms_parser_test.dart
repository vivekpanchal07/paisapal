import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/sms/sms_parser.dart';

/// Runs every message in test/sms/samples/*.txt. See the README there.
void main() {
  final files =
      Directory('test/sms/samples')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.txt'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('sample files exist', () => expect(files, isNotEmpty));

  for (final file in files) {
    final bank = file.uri.pathSegments.last;
    final blocks = file
        .readAsStringSync()
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'^---\s*$', multiLine: true));

    for (final (index, block) in blocks.indexed) {
      final lines = block.trim().split('\n');
      final header = lines.first;
      if (!header.startsWith('# expect:')) {
        fail('$bank message ${index + 1} has no "# expect:" line');
      }
      final body = lines.skip(1).join('\n');
      final fields = header.substring('# expect:'.length).split('|');
      final head = fields.first.trim().split(RegExp(r'\s+'));

      test('$bank #${index + 1}: ${fields.first.trim()}', () {
        final result = parseSms(body);
        final kind = head[0];

        if (kind == 'ignored') {
          expect(result.kind, SmsKind.ignored, reason: '$result');
          expect(result.ignoreReason?.name, head[1]);
          return;
        }

        expect(result.kind.name, kind, reason: '$result');
        expect(result.amountPaise, Money.tryParse(head[1])?.paise);

        for (final field in fields.skip(1)) {
          final colon = field.indexOf(':');
          final key = field.substring(0, colon).trim();
          final raw = field.substring(colon + 1).trim();
          // "none" means an empty field, except for hints, which have a
          // value called none.
          final want = raw == 'none' && key != 'hint' ? null : raw;
          final got = switch (key) {
            'merchant' => result.merchant,
            'digits' => result.lastDigits,
            'ref' => result.referenceNo,
            'channel' => result.channel?.name,
            'date' => result.date?.toIso8601String().substring(0, 10),
            'hint' => result.hint.name,
            _ => throw ArgumentError('Unknown field "$key" in $bank'),
          };
          expect(got, want, reason: '$key in $result');
        }
      });
    }
  }
}
