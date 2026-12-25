import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/data/backup/drive_backup_repository.dart';

void main() {
  test('Drive API switched off', () {
    const body =
        '{"error":{"code":403,"status":"PERMISSION_DENIED",'
        '"errors":[{"reason":"accessNotConfigured"}],'
        '"details":[{"reason":"SERVICE_DISABLED"}]}}';
    expect(driveErrorMessage(403, body), contains('switched off'));
  });

  test('Drive access not given', () {
    const body =
        '{"error":{"code":403,"errors":[{"reason":"insufficientPermissions"}]}}';
    expect(driveErrorMessage(403, body), contains('not allowed'));
  });

  test('expired sign-in', () {
    expect(
      driveErrorMessage(401, '{"error":{"code":401}}'),
      contains('run out'),
    );
  });

  test('unknown body falls back to the code', () {
    expect(driveErrorMessage(500, 'oops'), 'Google Drive said no (500).');
  });
}
