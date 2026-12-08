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
                Container(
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
                    children: <Widget>[
                      const Text('STOCK'),
                      Divider(
                        height: 8,
                        thickness: 0.2,
                        color: VardhmanColors.darkGrey,
                      ),
                      const SizedBox(height: 8),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A rail-style entry (icon over label) that runs an action, such as opening
/// a popup, instead of switching tab.
class _ActionTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: <Widget>[
              Container(
                width: 56,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: ThemeVariants.current.primaryFill(),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: VardhmanColors.darkGrey,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
