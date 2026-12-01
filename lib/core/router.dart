import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/admin/admin_loans_pages.dart';
import '../features/admin/admin_shell.dart';
import '../features/admin/cash_page.dart';
import '../features/admin/dashboard_page.dart';
import '../features/admin/members_pages.dart';
import '../features/admin/misc_admin_pages.dart';
import '../features/admin/stats_page.dart';
import '../features/auth/auth_pages.dart';
import '../features/client/client_shell.dart';
import '../features/client/home_page.dart';
import '../features/client/loans_pages.dart';
import '../features/client/notifications_page.dart';
import '../features/client/profile_page.dart';
import '../features/client/savings_page.dart';
import 'session.dart';

final _rootKey = GlobalKey<NavigatorState>();

const _publicRoutes = {'/login', '/register', '/forgot'};
const _sharedRoutes = {'/notifications', '/profile/edit'};

String? _redirect(BuildContext context, GoRouterState state) {
  final s = AppSession.instance;
  final loc = state.matchedLocation;

  if (s.loading) return loc == '/splash' ? null : '/splash';
  if (!s.signedIn) return _publicRoutes.contains(loc) ? null : '/login';

  final p = s.profile;
  if (p == null) return loc == '/pending' ? null : '/pending';
  if (_sharedRoutes.contains(loc)) return null;

  if (p.isStaff) return loc.startsWith('/admin') ? null : '/admin';
  if (!p.isActive) return loc == '/pending' ? null : '/pending';
  return loc.startsWith('/app') ? null : '/app';
}

final router = GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/splash',
  refreshListenable: AppSession.instance,
  redirect: _redirect,
  routes: [
    GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
    GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
    GoRoute(path: '/register', builder: (_, _) => const RegisterPage()),
    GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordPage()),
    GoRoute(path: '/pending', builder: (_, _) => const PendingPage()),
    GoRoute(path: '/notifications', builder: (_, _) => const NotificationsPage()),
    GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfilePage()),

    // ---------------------------------------------------- Espace membre
    GoRoute(path: '/app/loans/new', builder: (_, _) => const LoanRequestPage()),
    GoRoute(
      path: '/app/loans/:id',
      builder: (_, s) => LoanDetailPage(id: s.pathParameters['id']!),
    ),
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => ClientShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/app', builder: (_, _) => const HomePage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/app/savings', builder: (_, _) => const SavingsPage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/app/loans', builder: (_, _) => const LoansPage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/app/profile', builder: (_, _) => const ProfilePage())],
        ),
      ],
    ),

    // ---------------------------------------------- Espace agent / admin
    ShellRoute(
      builder: (_, state, child) => AdminShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/admin', builder: (_, _) => const DashboardPage()),
        GoRoute(path: '/admin/members', builder: (_, _) => const MembersPage()),
        GoRoute(path: '/admin/members/new', builder: (_, _) => const NewMemberPage()),
        GoRoute(
          path: '/admin/members/:id',
          builder: (_, s) => MemberDetailPage(id: s.pathParameters['id']!),
        ),
        GoRoute(path: '/admin/loans', builder: (_, _) => const AdminLoansPage()),
        GoRoute(
          path: '/admin/loans/:id',
          builder: (_, s) => AdminLoanDetailPage(id: s.pathParameters['id']!),
        ),
        GoRoute(path: '/admin/cash', builder: (_, _) => const CashPage()),
        GoRoute(path: '/admin/stats', builder: (_, _) => const StatsPage()),
        GoRoute(path: '/admin/transactions', builder: (_, _) => const TransactionsPage()),
        GoRoute(path: '/admin/products', builder: (_, _) => const ProductsPage()),
        GoRoute(path: '/admin/broadcast', builder: (_, _) => const BroadcastPage()),
        GoRoute(path: '/admin/profile', builder: (_, _) => const ProfilePage(embedded: true)),
      ],
    ),
  ],
);
