import 'package:dropdown_search/dropdown_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/branch_stock.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/catalog_search_field.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/shade_jde_check.dart';
import 'package:vardhman_b2b/common/shade_uom_lookup.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/stock/stock_order_dialog.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

/// Branch plant checked by ORCH_55_BRANCH_STOCK_CHECK: the user's Vardhman
/// branch, as My Details shows it under "Your Vardhman branch" > Branch
/// ([UserController.branchPlant]); empty before it is loaded. PY checks
/// the MTS plant 1090152 for now.
String get stockCheckBranchPlant {
  // for PD
  // return Get.find<UserController>(tag: 'userController').branchPlant.trim();
  // for PY
  return '1090152';
}

/// Checks stock of one item at the user's branch. Article, Shade and UOM work
/// as on the New Order forms: the Article is picked from the item catalog,
/// its shades fill the Shade list (a typed shade JDE has is taken too), and
/// the shade gives the UOM (one: set and locked, several: a choice). The
/// segments are joined into the JDE 2nd item number (UOM from the 8th
/// character, shade from the 13th) and sent. The quantity is not sent: it
/// is compared with the answer, shown in a small popup. Enough:
/// "Available". Too little: "Available quantity is N". None: "Not
/// available". Clearing a field clears the fields after it and the
/// Quantity. The header, drawn with the current theme's backdrop, carries
/// the note on stock allocation.
class StockCheckDialog extends StatefulWidget {
  const StockCheckDialog({super.key});

  @override
  State<StockCheckDialog> createState() => _StockCheckDialogState();
}

enum _Outcome { available, short, none, itemNotFound, failed }

class _StockCheckDialogState extends State<StockCheckDialog> {
  final _catalogController = Get.find<CatalogController>();

  final rxArticle = ''.obs;
  final rxShade = ''.obs;

  /// "UOM - description", as the New Order UOM field shows it.
  final rxUomWithDesc = ''.obs;
  final rxQuantity = ''.obs;

  /// The article's shades (SWT swatches left out, as on Bulk).
  final rxShades = <String>[].obs;

  /// UOMs of the Article / Shade picked.
  final rxUoms = <String>[].obs;
  final rxUomsLoading = false.obs;

  /// Article and Shade are picked and JDE gave no UOM for them.
  final rxNoUom = false.obs;

  /// Missing fields shown in red once Check Stock was pressed.
  final rxShowErrors = false.obs;

  final _shadeUomLookup = ShadeUomLookup();
  final _shadeCheck = ShadeJdeCheck(blockSwt: true);

  final _shadeDropdownKey = GlobalKey<DropdownSearchState<String>>();

  /// Shade -> UOMs of the article, loaded with its shades.
  Map<String, List<String>> _shadeUoms = const {};

  /// The article's shades loading, for a Shade field opened meanwhile.
  Future<void>? _shadesLoading;

  bool _openShadeWhenLoaded = false;

  late final List<Worker> _workers;

  @override
  void initState() {
    super.initState();

    _workers = [
      // Any other field cleared clears the Quantity too (Article and Shade
      // clear the fields after them when they are picked or cleared).
      for (final rx in [rxArticle, rxShade, rxUomWithDesc])
        ever(rx, (String value) {
          if (value.trim().isEmpty) rxQuantity.value = '';
        }),
    ];
  }

  @override
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }

    super.dispose();
  }

  /// The catalog's articles, as the New Order Article field lists them.
  List<String> get _articles => _catalogController.orderItems
      .map((item) => item.article.trim())
      .where((article) => article.isNotEmpty)
      .toSet()
      .toList()
    ..sort();

  /// The article's UOMs in the item catalog.
  Set<String> _catalogUomsOf(String article) => _catalogController.orderItems
      .where((item) => item.article.trim() == article)
      .map((item) => item.uom.trim())
      .toSet();

  String get _uom => rxUomWithDesc.value.split(' - ').first.trim();

  /// The JDE 2nd item number ([getItemNumber]): the UOM from the 8th
  /// character, the shade from the 13th (article padded to 7, UOM to 5),
  /// e.g. "036139 AC   036139".
  String get _itemNumber => getItemNumber(
        article: rxArticle.value.trim(),
        uom: _uom,
        shade: rxShade.value.trim(),
      );

  /// Logs [itemNumber] one character per box with its place (from 1), so
  /// the spaces can be counted in the console:
  /// [1:0][2:3][3:6][4:1][5:3][6:9][7:␣][8:A][9:C][10:␣]...
  static void _logItemNumber(String itemNumber) {
    final boxes = StringBuffer();

    for (var i = 0; i < itemNumber.length; i++) {
      final char = itemNumber[i];

      boxes.write('[${i + 1}:${char == ' ' ? '␣' : char}]');
    }

    debugPrint('[STOCK] Item number "$itemNumber" '
        '(${itemNumber.length} characters)');
    debugPrint('[STOCK] $boxes');
  }

  static String _uomLabel(String uom) {
    final description = Get.isRegistered<OrderReviewController>()
        ? Get.find<OrderReviewController>().getUomDescription(uom).trim()
        : '';

    return description.isEmpty ? uom : '$uom - $description';
  }

  void _clearUoms() {
    rxUomWithDesc.value = '';
    rxUoms.clear();
    rxUomsLoading.value = false;
    rxNoUom.value = false;
  }

  /// Article picked or cleared: its shades are loaded into the Shade list,
  /// which opens once they are there.
  void _onArticlePicked(String article) {
    rxShade.value = '';
    rxShades.clear();
    _shadeUoms = const {};
    _clearUoms();

    final picked = article.trim();

    if (picked.isEmpty) {
      _shadesLoading = null;
      return;
    }

    _openShadeWhenLoaded = true;

    _shadesLoading =
        _shadeUomLookup.forArticle(picked, _catalogController.orderItems).then(
      (shadeUoms) {
        if (!mounted || rxArticle.value.trim() != picked) return;

        _shadeUoms = shadeUoms;

        rxShades.assignAll(
          shadeUoms.keys.where((shade) => !shade.startsWith('SWT')).toList()
            ..sort(),
        );

        if (_openShadeWhenLoaded) {
          _openShadeWhenLoaded = false;

          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _shadeDropdownKey.currentState?.openDropDownSearch(),
          );
        }
      },
    );
  }

  /// For the Shade field opened while the article's shades still load.
  Future<void> _waitForShades() async {
    _openShadeWhenLoaded = false;

    final loading = _shadesLoading;

    if (loading != null && rxShades.isEmpty) {
      try {
        await loading;
      } catch (_) {}
    }
  }

  /// Shade picked: its UOMs from the article's shade list, else from JDE
  /// for the Article + Shade (kept to the article's catalog UOMs), as New
  /// Order does. One is set and locked; several are offered.
  Future<void> _onShadePicked(String shade) async {
    _clearUoms();

    final article = rxArticle.value.trim();
    final picked = shade.trim();

    if (article.isEmpty || picked.isEmpty) return;

    var uoms = _shadeUoms[picked] ?? const <String>[];

    if (uoms.isEmpty) {
      rxUomsLoading.value = true;

      final catalogUoms = _catalogUomsOf(article);

      uoms = (await Api.fetchUomsForShade(article: article, shade: picked))
          .where(catalogUoms.contains)
          .toList();

      // Article or Shade changed meanwhile.
      if (!mounted ||
          rxArticle.value.trim() != article ||
          rxShade.value.trim() != picked) {
        return;
      }

      rxUomsLoading.value = false;
    }

    rxUoms.assignAll(uoms);
    rxNoUom.value = uoms.isEmpty;

    if (uoms.length == 1) {
      rxUomWithDesc.value = _uomLabel(uoms.first);
    }
  }

  bool get _quantityIsValid => (num.tryParse(rxQuantity.value.trim()) ?? 0) > 0;

  /// Article, Shade, UOM and Quantity are all given; else they show in red.
  bool _checkFields() {
    rxShowErrors.value = true;

    return rxArticle.value.trim().isNotEmpty &&
        rxShade.value.trim().isNotEmpty &&
        _uom.isNotEmpty &&
        _quantityIsValid;
  }

  /// Closes Stock Check and opens the order modal for this item
  /// ([openStockCheckOrder]): Article, Shade, UOM and Quantity locked, the
  /// order fields (Merchandiser, PO, Buyer...) to fill in; Continue adds
  /// the line to a new Bulk order.
  Future<void> _placeOrder() async {
    if (!_checkFields()) return;

    final orderNumber = await Api.fetchDraftOrderNumber();

    if (!mounted) return;

    if (orderNumber == null) {
      toastification.show(
        autoCloseDuration: const Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: const Text('Failed to fetch new order number!'),
      );

      return;
    }

    final article = rxArticle.value.trim();
    final uom = _uom;
    final shade = rxShade.value.trim();
    final quantity = rxQuantity.value.trim();

    Navigator.of(context).pop();

    openStockCheckOrder(
      orderNumber: orderNumber,
      article: article,
      uom: uom,
      shade: shade,
      quantity: quantity,
    );
  }

  Future<void> _check() async {
    if (!_checkFields()) return;

    final requested = num.parse(rxQuantity.value.trim());

    final branchPlant = stockCheckBranchPlant;

    if (branchPlant.isEmpty) {
      toastification.show(
        autoCloseDuration: const Duration(seconds: 4),
        primaryColor: VardhmanColors.red,
        title: const Text('Your Vardhman branch is not known yet'),
        description: const Text('Please try again in a moment.'),
      );

      return;
    }

    _logItemNumber(_itemNumber);
    debugPrint('[STOCK] Branch plant "$branchPlant" (My Details > Branch)');

    final result = await Api.checkBranchStock(
      itemNumber: _itemNumber,
      branchPlant: branchPlant,
    );

    if (!mounted) return;

    final stock = result.stock;

    final available = stock?.available ?? 0;

    final outcome = stock == null
        ? result.error == BranchStockError.itemNotFound
            ? _Outcome.itemNotFound
            : _Outcome.failed
        : available >= requested
            ? _Outcome.available
            : available > 0
                ? _Outcome.short
                : _Outcome.none;

    final placeOrder = await showDialog<bool>(
      context: context,
      builder: (_) => _ResultPopup(outcome: outcome, available: available),
    );

    if (placeOrder == true && mounted) {
      // Short of stock: the order is placed for what is available.
      if (outcome == _Outcome.short) {
        rxQuantity.value = _formatQuantity(available);
      }

      await _placeOrder();
    }
  }

  /// Clears every field, the lists and the result.
  void _reset() {
    rxArticle.value = '';
    rxShade.value = '';
    rxQuantity.value = '';
    rxShades.clear();
    _shadeUoms = const {};
    _shadesLoading = null;
    _openShadeWhenLoaded = false;
    _clearUoms();
    rxShowErrors.value = false;
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveDialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 820,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _Header(),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Obx(_fields),
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        OutlinedButton.icon(
                          onPressed: _reset,
                          icon: Icon(
                            Icons.restart_alt_rounded,
                            size: 18,
                            color: VardhmanColors.darkGrey,
                          ),
                          label: Text(
                            'Reset',
                            style: TextStyle(color: VardhmanColors.darkGrey),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: VardhmanColors.darkGrey,
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Wraps on a phone instead of overflowing.
                        Expanded(
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(
                                  'Close',
                                  style: TextStyle(
                                    color: VardhmanColors.darkGrey,
                                  ),
                                ),
                              ),
                              PrimaryButton(
                                text: 'Check Stock',
                                iconData: Icons.inventory_2_outlined,
                                onPressed: _check,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Article, Shade, UOM and Quantity side by side (two by two on a phone),
  /// in the New Order fields.
  Widget _fields() {
    final showErrors = rxShowErrors.value;
    final hasArticle = rxArticle.value.trim().isNotEmpty;
    final hasShade = rxShade.value.trim().isNotEmpty;
    final uoms = rxUoms.toList();
    final uomsLoading = rxUomsLoading.value;
    final noUom = rxNoUom.value;

    final fields = <Widget>[
      CatalogSearchField(
        inputFormatters: [capitalFormatter],
        labelText: 'Article',
        isRequired: true,
        hasError: showErrors,
        rxString: rxArticle,
        searchList: _articles,
        waitForItems: _catalogController.waitForOrderItems,
        readSearchList: () => _articles,
        onChanged: _onArticlePicked,
      ),
      CatalogSearchField(
        inputFormatters: [capitalFormatter],
        labelText: 'Shade',
        isRequired: true,
        hasError: showErrors,
        isEnabled: hasArticle,
        rxString: rxShade,
        dropdownKey: _shadeDropdownKey,
        searchList: rxShades.toList(),
        waitForItems: _waitForShades,
        readSearchList: () => rxShades.toList(),
        // The article's shades, or a typed shade JDE has (any article);
        // random text: "No record found".
        shouldEnforceList: false,
        acceptsTyped: _shadeCheck.offersTyped,
        emptyText: 'No record found',
        onChanged: _onShadePicked,
      ),
      CatalogSearchField(
        labelText: uomsLoading ? 'UOM (loading…)' : 'UOM',
        isRequired: true,
        hasError: showErrors || noUom,
        // Follows from the shade: locked when there is only one.
        isEnabled: hasShade && uoms.length > 1,
        isSearchboxEnabled: false,
        rxString: rxUomWithDesc,
        searchList: uoms.map(_uomLabel).toList(),
      ),
      NewOrderTextField(
        labelText: 'Quantity',
        isRequired: true,
        maxLength: 10,
        rxString: rxQuantity,
        hasError: showErrors && !_quantityIsValid,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^[1-9]\d*')),
        ],
        onSubmitted: _check,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, constraints) {
            const flexes = [2, 3, 3, 2];

            Widget row(int from, int to) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (var i = from; i < to; i++) ...[
                      if (i > from) const SizedBox(width: 4),
                      Expanded(flex: flexes[i], child: fields[i]),
                    ],
                  ],
                );

            if (constraints.maxWidth >= 560) {
              return row(0, 4);
            }

            return Column(children: <Widget>[row(0, 2), row(2, 4)]);
          },
        ),
        if (noUom)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              'No UOM found in JDE for this Article and Shade.',
              style: TextStyle(color: VardhmanColors.error, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return ThemeBackdrop(
      variant: ThemeVariants.current,
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 8, 20),
        child: Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: ThemeVariants.current.primaryFill(),
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Stock Check',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text.rich(
                    const TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: 'Note: ',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(
                          text: 'Stock is subject to availability and may be '
                              'allocated to other customers. Please place your '
                              'order immediately to secure the quantity.',
                        ),
                      ],
                    ),
                    style: TextStyle(
                      color: Colors.white.withAlpha(220),
                      fontSize: 15,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

/// [value] without a trailing ".0" when it is whole.
String _formatQuantity(num value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();

/// The answer of a check in a small popup: "Available", "Available
/// quantity is N" when there is less than asked, "Not available" when there
/// is none. The requested quantity is never repeated. The answer and its
/// button sit side by side: Place Order when all of it is in stock, Place
/// Order with available qty when there is less; either closes it with true.
/// The cross (or a tap outside) closes it.
class _ResultPopup extends StatelessWidget {
  const _ResultPopup({required this.outcome, required this.available});

  final _Outcome outcome;
  final num available;

  @override
  Widget build(BuildContext context) {
    final stock = _formatQuantity(available);

    // UAT-7: Place Order is off, only the availability text is shown.
    // final String? buttonText = switch (outcome) {
    //   _Outcome.available => 'Place Order',
    //   _Outcome.short => 'Place Order with available qty',
    //   _ => null,
    // };
    const String? buttonText = null;

    final (Color color, IconData icon, String title, String? detail) =
        switch (outcome) {
      _Outcome.available => (
          VardhmanColors.green,
          Icons.check_circle_rounded,
          'Available',
          null,
        ),
      _Outcome.short => (
          VardhmanColors.orange,
          Icons.info_rounded,
          'Available quantity is $stock',
          null,
        ),
      _Outcome.none => (
          VardhmanColors.error,
          Icons.cancel_rounded,
          'Not available',
          null,
        ),
      // JDE error 0267: the item number is not in the Item Master.
      _Outcome.itemNotFound => (
          VardhmanColors.error,
          Icons.cancel_rounded,
          'Item Number Invalid, please contact VYTL Support Team.',
          null,
        ),
      _Outcome.failed => (
          VardhmanColors.orange,
          Icons.error_outline_rounded,
          'Could not check stock',
          'No stock found at your branch, or the service did not respond. Check '
              'the details and retry.',
        ),
    };

    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      // No OK button: the cross closes it.
      title: Align(
        alignment: Alignment.centerRight,
        child: IconButton(
          tooltip: 'Close',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.close, size: 20, color: VardhmanColors.darkGrey),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      titlePadding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: 260,
          maxWidth: buttonText == null ? 340 : 560,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Icon, answer and its button on one line.
            Padding(
              padding: EdgeInsets.only(bottom: buttonText == null ? 0 : 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, color: color, size: 26),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (buttonText != null) ...[
                    const SizedBox(width: 20),
                    PrimaryButton(
                      text: buttonText,
                      iconData: Icons.shopping_cart_checkout_rounded,
                      onPressed: () async => Navigator.of(context).pop(true),
                    ),
                  ],
                ],
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: VardhmanColors.darkGrey, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
