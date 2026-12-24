import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_tab_bar.dart';
import '../features/budgets/budgets_screen.dart';
import '../features/budgets/edit_budget_screen.dart';
import '../features/friends/friends_screen.dart';
import '../features/home/cash_expense_screen.dart';
import '../features/home/home_screen.dart';
import '../features/setup/permissions_screen.dart';
import '../features/sort/sort_message_screen.dart';
import '../features/sort/sort_screen.dart';
import 'providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: ref.read(initialLocationProvider),
    routes: [
      GoRoute(
        path: '/setup',
        builder: (context, state) => const PermissionsScreen(),
      ),
      GoRoute(
        path: '/add-cash',
        builder: (context, state) => const CashExpenseScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _TabShell(shell: shell),
        branches: [
          _tab('/home', const HomeScreen()),
          _tab(
            '/sort',
            const SortScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) => SortMessageScreen(
                  key: ValueKey(state.pathParameters['id']),
                  transactionId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          _tab(
            '/budgets',
            const BudgetsScreen(),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) => const EditBudgetScreen(),
              ),
            ],
          ),
          _tab('/split', const FriendsScreen()),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

StatefulShellBranch _tab(
  String path,
  Widget screen, {
  List<RouteBase> routes = const [],
}) {
  return StatefulShellBranch(
    routes: [
      GoRoute(path: path, builder: (context, state) => screen, routes: routes),
    ],
  );
}

class _TabShell extends ConsumerWidget {
  const _TabShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      // Dark status bar icons on Ground. Home's Ink header asks for light.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: shell,
      ),
      bottomNavigationBar: AppTabBar(
        currentIndex: shell.currentIndex,
        sortBadgeCount: ref.watch(pendingProvider).value?.length ?? 0,
        // Tapping the current tab again goes back to its first page.
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
