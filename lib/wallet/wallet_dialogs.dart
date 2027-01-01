import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/constants.dart';

/// A dialog card with a header in the active theme (as Stock Check):
/// [icon], [title], an optional close cross, then [child].
class WalletDialogFrame extends StatelessWidget {
  const WalletDialogFrame({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.canClose = true,
    this.onClose,
    this.maxWidth = 560,
  });

  final IconData icon;

  final String title;

  final String? subtitle;

  /// False while money is moving: no cross.
  final bool canClose;

  /// What the cross does; closes the dialog unless given.
  final VoidCallback? onClose;

  final double maxWidth;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeVariants.current;

    return AdaptiveDialog(
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ThemeBackdrop(
              variant: theme,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: theme.primaryFill(),
                      ),
                      child: Icon(icon, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (canClose)
                      IconButton(
                        tooltip: 'Close',
                        onPressed: onClose ?? () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, color: Colors.white),
                      )
                    else
                      // As tall as the cross: the header keeps its height.
                      const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

/// Label / value lines of a confirm or result dialog.
class WalletFacts extends StatelessWidget {
  const WalletFacts(this.facts, {super.key});

  final Map<String, String> facts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: <Widget>[
        for (final fact in facts.entries)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 150,
                child: Text(
                  fact.key,
                  style: TextStyle(color: VardhmanColors.darkGrey),
                ),
              ),
              Expanded(
                child: SelectableText(
                  fact.value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Kind of a result dialog: its colour and icon.
enum WalletResultKind { success, pending, unknown, failed }

/// A message with OK. [barrierDismissible] off: closes only with OK. [extra]
/// adds a button before OK (e.g. Top Up, Retry save).
Future<void> showWalletResult({
  required WalletResultKind kind,
  required String title,
  String? message,
  Map<String, String> facts = const {},
  Widget Function(BuildContext context)? extra,
}) {
  final (color, icon) = switch (kind) {
    WalletResultKind.success => (VardhmanColors.green, Icons.check_circle),
    WalletResultKind.pending => (Colors.orange.shade700, Icons.schedule),
    WalletResultKind.unknown => (Colors.orange.shade700, Icons.help),
    WalletResultKind.failed => (VardhmanColors.red, Icons.cancel),
  };

  return Get.dialog(
    PopScope(
      canPop: false,
      child: WalletDialogFrame(
        icon: icon,
        title: title,
        canClose: false,
        maxWidth: 480,
        child: Builder(
          builder: (context) => SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: <Widget>[
                Icon(icon, color: color, size: 48),
                if (message != null) Text(message, textAlign: TextAlign.center),
                if (facts.isNotEmpty) WalletFacts(facts),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    if (extra != null) extra(context),
                    PrimaryButton(
                      text: 'OK',
                      iconData: Icons.done,
                      onPressed: () async => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    barrierDismissible: false,
  );
}

/// Asks [title] with [facts]; true when [confirmText] is pressed.
Future<bool> confirmWallet({
  required String title,
  required IconData icon,
  required Map<String, String> facts,
  required String confirmText,
  String? note,
}) async {
  final confirmed = await Get.dialog<bool>(
    WalletDialogFrame(
      icon: icon,
      title: title,
      maxWidth: 480,
      child: Builder(
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: <Widget>[
              WalletFacts(facts),
              if (note != null)
                Text(note, style: TextStyle(color: VardhmanColors.darkGrey)),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  PrimaryButton(
                    text: confirmText,
                    iconData: Icons.done,
                    onPressed: () async => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  return confirmed == true;
}

/// Runs [work] behind a loader that cannot be closed, with the browser's
/// "leave site?" warning on, so the user cannot leave while money moves.
Future<T> whileMoneyMoves<T>(String text, Future<T> Function() work) async {
  Get.dialog(
    PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: <Widget>[
                const ThreadLoader(),
                Text(text, textAlign: TextAlign.center),
                const Text(
                  'Please do not close or refresh this page.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    barrierDismissible: false,
  );

  try {
    return await warnBeforeLeaving(work);
  } finally {
    Get.back();
  }
}

/// The browser's "leave site?" warning, until cancelled; only while [when]
/// says so, if given.
StreamSubscription<html.Event> listenBeforeLeaving({bool Function()? when}) =>
    html.window.onBeforeUnload.listen((event) {
      if (when != null && !when()) return;

      event.preventDefault();

      if (event is html.BeforeUnloadEvent) event.returnValue = '';
    });

/// Runs [work] with the browser's "leave site?" warning on.
Future<T> warnBeforeLeaving<T>(Future<T> Function() work) async {
  final subscription = listenBeforeLeaving();

  try {
    return await work();
  } finally {
    // Takes effect at once; nothing to wait for.
    unawaited(subscription.cancel());
  }
}
