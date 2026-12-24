import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'app/router.dart';
import 'platform/notifications.dart';
import 'platform/permissions.dart';
// Not called from here, but it must be compiled into the app: Android starts
// it directly when an SMS arrives.
// ignore: unused_import
import 'platform/sms_background.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  late final ProviderContainer container;
  await SortNotifications.init(
    onOpen: (route) => container.read(routerProvider).go(route),
  );
  final launchedFor = await SortNotifications.launchRoute();
  final permissions = await const AppPermissions().status();

  final start = permissions.allGranted ? (launchedFor ?? '/home') : '/setup';
  container = ProviderContainer(
    overrides: [initialLocationProvider.overrideWithValue(start)],
  );

  runApp(
    UncontrolledProviderScope(container: container, child: const PaisaPalApp()),
  );
}
