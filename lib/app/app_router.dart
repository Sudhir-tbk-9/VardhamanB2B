import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/home/home_controller.dart';
import 'package:vardhman_b2b/home/home_scaffold.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/login/login_controller.dart';
import 'package:vardhman_b2b/login/login_view.dart';

/// URL of each home tab, in nav rail order: 0–3 orders, 4 invoices (see
/// NavRail). main() switches Flutter web to path URLs, so these show as
/// `…/vytldev/open` and the server has to answer every such path with the
/// app's index.html. The gateway still returns to the bare app URL.
const homeTabPaths = <String>[
  '/sampling',
  '/labdip',
  '/dtm',
  '/bulk',
  '/open',
  // Side menu > Reports > Status Report.
  statusReportPath,
];

/// Status Report page, opened from the side menu (Reports).
const statusReportPath = '/status-report';

/// Index of [statusReportPath] in [homeTabPaths].
const statusReportIndex = 5;

/// The old Paid page, now the Paid tab of `/open`.
const _paidPath = '/paid';

const _loginPath = '/login';

/// The home tab the user was sent to `/login` from, opened once they are
/// logged in.
String? _tabAfterLogin;

/// Nav rail index for [path], or null when it is not a home tab.
int? homeTabIndexOf(String path) {
  final index = homeTabPaths.indexOf(path);

  return index == -1 ? null : index;
}

/// The app's routes. The URL decides which home tab is shown, so a refresh,
/// the browser back / forward buttons and coming back from an external link
/// keep the tab. The login flow itself still runs on
/// [LoginController.rxLoginState]: the router only sends the user to
/// `/login` until it is [LoginState.loggedIn], and then on to the tab they
/// asked for.
///
/// Lazily created on first use, which is in [App.build], after main() has
/// registered [LoginController].
final appRouter = GoRouter(
  // Shared with GetX so Get.dialog, Get.back and Get.showSnackbar use the
  // router's navigator.
  navigatorKey: Get.key,
  initialLocation: '/',
  refreshListenable: _RxListenable(Get.find<LoginController>().rxLoginState),
  redirect: _redirect,
  routes: <RouteBase>[
    GoRoute(
      path: _loginPath,
      pageBuilder: (context, state) => const NoTransitionPage(
        child: _LoginGate(),
      ),
    ),
    GoRoute(
      path: '/:tab',
      // One page key for every tab, so switching tabs updates the same
      // HomeScaffold (and its kept-alive tabs) instead of pushing a new page.
      pageBuilder: (context, state) => NoTransitionPage(
        key: const ValueKey('home'),
        child: HomeScaffold(
          tabIndex: homeTabIndexOf(state.matchedLocation) ?? 0,
        ),
      ),
    ),
  ],
);

String? _redirect(BuildContext context, GoRouterState state) {
  final path = state.uri.path;

  final isLoggedIn =
      Get.find<LoginController>().rxLoginState.value == LoginState.loggedIn;

  if (!isLoggedIn) {
    if (path == _loginPath) {
      return null;
    }

    // Remember the tab so it opens once the user has logged in again. Kept
    // in memory rather than as a query parameter so the address bar shows a
    // plain `/login`.
    if (homeTabIndexOf(path) != null) {
      _tabAfterLogin = path;
    }

    return _loginPath;
  }

  // A saved link to the old Paid page opens Invoices on its Paid tab.
  if (path == _paidPath) {
    if (Get.isRegistered<InvoicesController>()) {
      Get.find<InvoicesController>().tabController.index =
          InvoicesController.paidTabIndex;
    }

    return homeTabPaths[4];
  }

  if (homeTabIndexOf(path) != null) {
    _tabAfterLogin = null;

    return null;
  }

  // Logged in on /login, the bare app URL (e.g. the gateway's return) or an
  // unknown path. A resumed session (refresh, external link) goes back to
  // the tab asked for before login; otherwise the one set at login (payment
  // return marker), which after a fresh login is Sampling.
  final from = _tabAfterLogin;

  _tabAfterLogin = null;

  if (from != null && Get.find<LoginController>().isSessionResumed) {
    return from;
  }

  final navRailIndex = Get.isRegistered<HomeController>()
      ? Get.find<HomeController>().rxNavRailIndex.value
      : 0;

  // A payment return saved before Paid moved can still say 5 (Paid), now
  // the Status Report's index: payments come back to Invoices.
  return navRailIndex < 5
      ? homeTabPaths[navRailIndex]
      : homeTabPaths[4];
}

/// The login flow on `/login`, switched by [LoginController.rxLoginState]
/// exactly as `home:` used to be.
class _LoginGate extends StatelessWidget {
  const _LoginGate();

  @override
  Widget build(BuildContext context) {
    final loginController = Get.find<LoginController>();

    return Obx(
      () => switch (loginController.rxLoginState.value) {
        // Only the animated loader, no text.
        LoginState.unknown ||
        LoginState.resuming ||
        LoginState.loggedIn =>
          const Scaffold(
            body: Center(
              child: ThreadLoader(),
            ),
          ),
        _ => LoginView(),
      },
    );
  }
}

/// Lets the router re-run [_redirect] whenever a GetX observable changes.
class _RxListenable extends ChangeNotifier {
  _RxListenable(RxInterface<Object?> rx) {
    _subscription = rx.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();

    super.dispose();
  }
}
