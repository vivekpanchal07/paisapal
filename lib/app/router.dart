import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_tab_bar.dart';
import '../features/accounts/accounts_screen.dart';
import '../features/budgets/budgets_screen.dart';
import '../features/budgets/edit_budget_screen.dart';
import '../features/categories/categories_screen.dart';
import '../features/payment/payment_screen.dart';
import '../features/reports/report_category_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/friends/add_friend_screen.dart';
import '../features/friends/add_person_screen.dart';
import '../features/friends/archived_screen.dart';
import '../features/friends/find_friend_screen.dart';
import '../features/friends/friend_screen.dart';
import '../features/friends/friends_screen.dart';
import '../features/friends/group_screen.dart';
import '../features/friends/join_group_screen.dart';
import '../features/friends/new_group_screen.dart';
import '../features/friends/settle_up_screen.dart';
import '../features/friends/split_bill_screen.dart';
import '../features/friends/your_details_screen.dart';
import '../features/payment/add_payment_screen.dart';
import '../features/payment/all_payments_screen.dart';
import '../features/home/home_screen.dart';
import '../features/settings/app_notifications_screen.dart';
import '../features/settings/gmail_screen.dart';
import '../features/settings/restore_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/setup/permissions_screen.dart';
import '../features/sort/sort_message_screen.dart';
import '../features/sort/sort_screen.dart';
import '../features/sort/notification_test_screen.dart';
import '../features/sort/test_message_screen.dart';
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
        path: '/add-payment',
        builder: (context, state) => const AddPaymentScreen(),
      ),
      GoRoute(
        path: '/payments',
        builder: (context, state) => const AllPaymentsScreen(),
      ),
      GoRoute(
        path: '/accounts',
        builder: (context, state) => const AccountsScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/app-notifications',
        builder: (context, state) => const AppNotificationsScreen(),
      ),
      GoRoute(path: '/gmail', builder: (context, state) => const GmailScreen()),
      GoRoute(
        path: '/restore',
        builder: (context, state) => const RestoreScreen(),
      ),
      GoRoute(
        path: '/categories',
        builder: (context, state) => const CategoriesScreen(),
      ),
      // Tapping a payment in Recent (designs 29 and 30).
      GoRoute(
        path: '/payment/:id',
        builder: (context, state) =>
            PaymentScreen(transactionId: state.pathParameters['id']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _TabShell(shell: shell),
        branches: [
          _tab('/home', const HomeScreen()),
          _tab(
            '/sort',
            const SortScreen(),
            routes: [
              // Before ':id', so "test" is not read as a payment id.
              GoRoute(
                path: 'test',
                builder: (context, state) => const TestMessageScreen(),
                routes: [
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) => const NotificationTestScreen(),
                  ),
                ],
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) => SortMessageScreen(
                  key: ValueKey(state.pathParameters['id']),
                  transactionId: state.pathParameters['id']!,
                ),
                routes: [
                  // "Split it": /sort/<id>/split?category=Food
                  GoRoute(
                    path: 'split',
                    builder: (context, state) => SplitBillScreen(
                      transactionId: state.pathParameters['id'],
                      categoryName: state.uri.queryParameters['category'],
                    ),
                  ),
                ],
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
              GoRoute(
                path: 'reports',
                builder: (context, state) => const ReportsScreen(),
                routes: [
                  // /budgets/reports/2026-12/<categoryId or "none">
                  GoRoute(
                    path: ':month/:categoryId',
                    builder: (context, state) => ReportCategoryScreen(
                      month: state.pathParameters['month']!,
                      categoryId: state.pathParameters['categoryId'] == 'none'
                          ? null
                          : state.pathParameters['categoryId'],
                    ),
                  ),
                ],
              ),
            ],
          ),
          _tab(
            '/split',
            const FriendsScreen(),
            routes: [
              GoRoute(
                path: 'details',
                builder: (context, state) => const YourDetailsScreen(),
              ),
              GoRoute(
                path: 'new-group',
                builder: (context, state) => const NewGroupScreen(),
              ),
              GoRoute(
                path: 'add-person',
                builder: (context, state) => const AddPersonScreen(),
              ),
              GoRoute(
                path: 'join',
                builder: (context, state) => const JoinGroupScreen(),
              ),
              // /split/add-friend finds someone by email. By name or code:
              // ?group=<id> for an existing friend, ?name=Aarav to start
              // with a name (may be empty).
              GoRoute(
                path: 'add-friend',
                builder: (context, state) => state.uri.queryParameters.isEmpty
                    ? const FindFriendScreen()
                    : AddFriendScreen(
                        key: ValueKey(state.uri.toString()),
                        groupId: state.uri.queryParameters['group'],
                        name: state.uri.queryParameters['name'],
                      ),
              ),
              GoRoute(
                path: 'archived',
                builder: (context, state) => const ArchivedScreen(),
              ),
              GoRoute(
                path: 'friend/:key',
                builder: (context, state) =>
                    FriendScreen(friendKey: state.pathParameters['key']!),
              ),
              GoRoute(
                path: 'group/:groupId',
                builder: (context, state) =>
                    GroupScreen(groupId: state.pathParameters['groupId']!),
                routes: [
                  GoRoute(
                    path: 'people',
                    builder: (context, state) => NewGroupScreen(
                      groupId: state.pathParameters['groupId'],
                    ),
                  ),
                  GoRoute(
                    path: 'add',
                    builder: (context, state) => SplitBillScreen(
                      groupId: state.pathParameters['groupId'],
                    ),
                  ),
                  GoRoute(
                    path: 'edit/:expenseId',
                    builder: (context, state) => SplitBillScreen(
                      groupId: state.pathParameters['groupId'],
                      expenseId: state.pathParameters['expenseId'],
                    ),
                  ),
                  GoRoute(
                    path: 'settle/:personId',
                    builder: (context, state) => SettleUpScreen(
                      groupId: state.pathParameters['groupId']!,
                      personId: state.pathParameters['personId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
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
    // Back steps back inside a tab first (go_router does that). At the start
    // of Sort, Budgets or Split it goes to Home; on Home it closes the app.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (shell.currentIndex != 0) {
          shell.goBranch(0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: _scaffold(ref),
    );
  }

  Widget _scaffold(WidgetRef ref) {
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
