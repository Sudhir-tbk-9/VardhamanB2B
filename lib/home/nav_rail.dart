import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import 'package:vardhman_b2b/app/app_router.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/stock/stock_check_dialog.dart';

/// The side menu: the logo, then Orders, Outstanding, Stock and Reports
/// cards.
///
/// Never scrolls: laid out at its full size, it is scaled down as a whole
/// when the window is shorter than that, so every entry stays in view.
class NavRail extends StatelessWidget {
  const NavRail({
    super.key,
    required this.selectedIndex,
    this.onSelected,
    this.hasBackdrop = true,
  });

  /// Paints the theme's backdrop behind the cards. False on the home screen,
  /// where one backdrop runs behind the rail, the header and the page.
  final bool hasBackdrop;

  /// Index into [homeTabPaths] of the tab shown.
  final int selectedIndex;

  /// Called after an entry is picked, e.g. to close the drawer the rail is
  /// in on a phone.
  final VoidCallback? onSelected;

  static const width = 140.0;

  void _select(BuildContext context, int index) {
    context.go(homeTabPaths[index]);

    onSelected?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ordersNavSelectedIndex = selectedIndex < 4 ? selectedIndex : null;

    // Invoices only: Status Report (5) is a page with no rail entry.
    final paymentsNavSelectedIndex = selectedIndex == 4 ? 0 : null;

    final menu = Container(
      padding: const EdgeInsets.all(8),
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: Image.asset(
              'assets/vytl_icon_white.png',
              width: 64,
              height: 64,
            ),
          ),
          const SizedBox(height: 24),
          _RailSection(
            title: 'ORDERS',
            height: 360,
            selectedIndex: ordersNavSelectedIndex,
            onSelected: (index) => _select(context, index),
            destinations: const [
              NavigationRailDestination(
                icon: FaIcon(FontAwesomeIcons.droplet, size: 16),
                label: Text('Sampling'),
              ),
              NavigationRailDestination(
                icon: FaIcon(FontAwesomeIcons.droplet, size: 16),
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
          const SizedBox(height: 24),
          // Paid invoices are a tab in Invoices (Open), not an entry here.
          _RailSection(
            title: 'OUTSTANDING',
            height: 140,
            selectedIndex: paymentsNavSelectedIndex,
            onSelected: (index) => _select(context, index + 4),
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.currency_rupee_rounded),
                label: Text('Invoices'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // A popup rather than a tab, so never shown as selected.
          _RailSection(
            title: 'STOCK',
            height: 140,
            // Narrower sides than the other cards, so "Stock Check" has the
            // room to sit on one line.
            horizontalPadding: 2,
            selectedIndex: null,
            onSelected: (_) {
              onSelected?.call();

              Get.dialog(const StockCheckDialog());
            },
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.inventory_2_outlined),
                // One line always: shrinks a little rather than wrap if a
                // browser's font runs wider.
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Stock Check',
                    maxLines: 1,
                    softWrap: false,
                    // Same size as the other entries' labels.
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // A page of its own (homeTabPaths index 5), selected while open.
          _RailSection(
            title: 'REPORTS',
            height: 140,
            horizontalPadding: 2,
            selectedIndex: selectedIndex == statusReportIndex ? 0 : null,
            onSelected: (_) => _select(context, statusReportIndex),
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.assignment_outlined),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Status Report',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final rail = SizedBox(
      width: width,
      // Full size when it fits; otherwise scaled down to the height, with
      // no scroller.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: menu,
      ),
    );

    return DefaultTextStyle(
      style: TextStyle(
        fontSize: 14,
        color: VardhmanColors.darkGrey,
        fontWeight: FontWeight.w500,
      ),
      child: hasBackdrop
          ? ThemeBackdrop(variant: ThemeVariants.current, child: rail)
          : rail,
    );
  }
}

/// A white card on the rail: [title], a divider, then [destinations] as a
/// [NavigationRail] in the app's red and grey.
class _RailSection extends StatelessWidget {
  const _RailSection({
    required this.title,
    required this.height,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    this.horizontalPadding = 12,
  });

  final String title;

  /// Inside the card's left and right border.
  final double horizontalPadding;

  /// Fixed, as the rail's full-size layout: the whole rail scales instead.
  final double height;

  final int? selectedIndex;

  final ValueChanged<int> onSelected;

  final List<NavigationRailDestination> destinations;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        border: Border.all(
          color: VardhmanColors.darkGrey,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(24),
        color: Colors.white,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 12,
      ),
      child: Column(
        children: <Widget>[
          // One line always ("OUTSTANDING" is the longest): shrinks rather
          // than wrap, which would push the entries past the card's bottom.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          Divider(
            height: 8,
            thickness: 0.2,
            // As wide in every card, also in one with narrower sides
            // (Stock).
            indent: 12 - horizontalPadding,
            endIndent: 12 - horizontalPadding,
            color: VardhmanColors.darkGrey,
          ),
          Flexible(
            child: NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelected,
              groupAlignment: 0,
              labelType: NavigationRailLabelType.all,
              useIndicator: true,
              backgroundColor: Colors.white,
              indicatorColor: VardhmanColors.red,
              selectedIconTheme: const IconThemeData(
                color: Colors.white,
                size: 26,
              ),
              selectedLabelTextStyle: TextStyle(
                color: VardhmanColors.red,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelTextStyle: TextStyle(
                color: VardhmanColors.darkGrey,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
              unselectedIconTheme: IconThemeData(
                color: VardhmanColors.darkGrey,
                size: 26,
              ),
              destinations: destinations,
            ),
          ),
        ],
      ),
    );
  }
}
