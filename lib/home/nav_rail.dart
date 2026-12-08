import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import 'package:vardhman_b2b/app/app_router.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/stock/stock_check_dialog.dart';

class NavRail extends StatelessWidget {
  const NavRail({
    super.key,
    required this.selectedIndex,
    this.onSelected,
  });

  /// Index into [homeTabPaths] of the tab shown.
  final int selectedIndex;

  /// Called after a tab is picked, e.g. to close the drawer the rail is in
  /// on a phone.
  final VoidCallback? onSelected;

  void _select(BuildContext context, int index) {
    context.go(homeTabPaths[index]);

    onSelected?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ordersNavSelectedIndex = selectedIndex < 4 ? selectedIndex : null;

    final paymentsNavSelectedIndex =
        selectedIndex > 3 ? selectedIndex - 4 : null;

    return DefaultTextStyle(
      style: TextStyle(
        fontSize: 13,
        color: VardhmanColors.darkGrey,
        fontWeight: FontWeight.w500,
      ),
      child: ThemeBackdrop(
        variant: ThemeVariants.current,
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(8),
            width: 120,
            child: Column(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: Image.asset(
                    'assets/vytl_icon_white.png',
                    width: 60,
                    height: 60,
                  ),
                ),
                const SizedBox(
                  height: 24,
                ),
                Container(
                  height: 310,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: VardhmanColors.darkGrey,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    color: Colors.white,
                  ),
                  padding: EdgeInsets.all(12),
                  child: Column(
                    children: [
                      const Text('ORDERS'),
                      Divider(
                        height: 8,
                        thickness: 0.2,
                        color: VardhmanColors.darkGrey,
                      ),
                      Flexible(
                        child: NavigationRail(
                          selectedIndex: ordersNavSelectedIndex,
                          onDestinationSelected: (value) =>
                              _select(context, value),
                          groupAlignment: 0,
                          labelType: NavigationRailLabelType.all,
                          useIndicator: true,
                          backgroundColor: Colors.white,
                          indicatorColor: VardhmanColors.red,
                          selectedIconTheme: const IconThemeData(
                            color: Colors.white,
                          ),
                          selectedLabelTextStyle: TextStyle(
                            color: VardhmanColors.red,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          unselectedLabelTextStyle: TextStyle(
                            color: VardhmanColors.darkGrey,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          unselectedIconTheme: IconThemeData(
                            color: VardhmanColors.darkGrey,
                          ),
                          destinations: const [
                            NavigationRailDestination(
                              icon: FaIcon(
                                FontAwesomeIcons.droplet,
                                size: 13,
                              ),
                              label: Text('Sampling'),
                            ),
                            NavigationRailDestination(
                              icon: FaIcon(
                                FontAwesomeIcons.droplet,
                                size: 13,
                              ),
                              label: Text('Labdip'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.factory),
                              label: Text('DTM'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.shopping_bag_outlined),
                              label: Text('Bulk'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(
                  height: 24,
                ),
                Container(
                  height: 190,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: VardhmanColors.darkGrey,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    color: Colors.white,
                  ),
                  padding: EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      const Text(
                        'INVOICES',
                      ),
                      Divider(
                        height: 8,
                        thickness: 0.2,
                        color: VardhmanColors.darkGrey,
                      ),
                      Flexible(
                        child: NavigationRail(
                          selectedIndex: paymentsNavSelectedIndex,
                          onDestinationSelected: (value) =>
                              _select(context, value + 4),
                          groupAlignment: 0,
                          labelType: NavigationRailLabelType.all,
                          useIndicator: true,
                          backgroundColor: Colors.white,
                          indicatorColor: VardhmanColors.red,
                          selectedIconTheme: const IconThemeData(
                            color: Colors.white,
                          ),
                          selectedLabelTextStyle: TextStyle(
                            color: VardhmanColors.red,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          unselectedLabelTextStyle: TextStyle(
                            color: VardhmanColors.darkGrey,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          unselectedIconTheme: IconThemeData(
                            color: VardhmanColors.darkGrey,
                          ),
                          destinations: const [
                            NavigationRailDestination(
                              icon: Icon(Icons.currency_rupee_rounded),
                              label: Text('Open'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.menu_book_sharp),
                              label: Text('Paid'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(
                  height: 24,
                ),
                // Just the button and its label, on the rail's backdrop.
                _ActionTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Stock Check',
                  tooltip: 'Check stock at MTS plant',
                  onTap: () {
                    onSelected?.call();
                    Get.dialog(const StockCheckDialog());
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small rail entry (3D button over a label) that runs an action, such as
/// opening a popup, instead of switching tab. The button wears the active
/// theme's primary gradient on a darker "edge" below it, so it looks raised;
/// a light sweep runs across it every few seconds, it lifts and glows on
/// hover and sinks onto its edge when pressed. Sits straight on the rail's
/// backdrop, so the label is white.
class _ActionTile extends StatefulWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile>
    with SingleTickerProviderStateMixin {
  static const _width = 52.0;
  static const _height = 32.0;

  /// How far the button stands above its edge.
  static const _depth = 4.0;

  /// Drives the light sweep (first part of each cycle) and the soft glow.
  late final _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  bool _hovered = false;
  bool _pressed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Still when the user asked for less motion.
    if (MediaQuery.of(context).disableAnimations) {
      _shine.stop();
    } else if (!_shine.isAnimating) {
      _shine.repeat();
    }
  }

  @override
  void dispose() {
    _shine.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final variant = ThemeVariants.current;

    final edgeColor = Color.lerp(variant.primary, Colors.black, 0.4)!;

    // Pressed: the button sinks onto its edge. Hovered: it rises a little.
    final lift = _pressed ? 1.0 : (_hovered ? _depth + 1 : _depth);

    const radius = BorderRadius.all(Radius.circular(_height / 2));

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AnimatedScale(
                  scale: _hovered && !_pressed ? 1.06 : 1,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: SizedBox(
                    width: _width,
                    height: _height + _depth + 1,
                    child: Stack(
                      children: <Widget>[
                        // The edge: a darker copy under the button, with
                        // the drop shadow, so the button looks raised.
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: _height,
                          child: AnimatedBuilder(
                            animation: _shine,
                            builder: (context, _) {
                              // Soft glow breathing with the cycle.
                              final glow = 0.5 +
                                  0.5 * (1 - (_shine.value * 2 - 1).abs());

                              return DecoratedBox(
                                decoration: BoxDecoration(
                                  color: edgeColor,
                                  borderRadius: radius,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(90),
                                      blurRadius: _pressed ? 3 : 8,
                                      offset: Offset(0, _pressed ? 1 : 4),
                                    ),
                                    BoxShadow(
                                      color: variant.primary.withAlpha(
                                        ((_hovered ? 150 : 80) * glow).round(),
                                      ),
                                      blurRadius: _hovered ? 16 : 12,
                                      spreadRadius: _hovered ? 1 : 0,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        // The button face.
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 110),
                          curve: Curves.easeOut,
                          left: 0,
                          right: 0,
                          bottom: lift,
                          height: _height,
                          child: ClipRRect(
                            borderRadius: radius,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: variant.primaryFill(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: radius,
                                border: Border.all(
                                  color: Colors.white.withAlpha(70),
                                ),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  // Gloss on the upper half.
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.center,
                                        colors: [
                                          Colors.white.withAlpha(95),
                                          Colors.white.withAlpha(0),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Light sweep across the face.
                                  AnimatedBuilder(
                                    animation: _shine,
                                    builder: (context, _) {
                                      // Sweeps during the first 35% of the
                                      // cycle, then rests.
                                      final t =
                                          (_shine.value / 0.35).clamp(0.0, 1.0);

                                      if (t == 0 || t == 1) {
                                        return const SizedBox.shrink();
                                      }

                                      return FractionalTranslation(
                                        translation: Offset(-1.2 + 2.4 * t, 0),
                                        child: Transform(
                                          alignment: Alignment.center,
                                          transform: Matrix4.skewX(-0.4),
                                          child: FractionallySizedBox(
                                            widthFactor: 0.35,
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.white.withAlpha(0),
                                                    Colors.white.withAlpha(130),
                                                    Colors.white.withAlpha(0),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  Center(
                                    child: Icon(
                                      widget.icon,
                                      color: Colors.white,
                                      size: 20,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black.withAlpha(80),
                                          blurRadius: 3,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
