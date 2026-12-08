import 'package:dropdown_search/dropdown_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/api.dart';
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

/// MTS branch plant checked by ORCH_55_BRANCH_STOCK_CHECK.
const mtsBranchPlant = '1090152';

/// Checks stock of one item at the MTS plant. Article, Shade and UOM work
/// as on the New Order forms: the Article is picked from the item catalog,
/// its shades fill the Shade list (a typed shade JDE has is taken too), and
/// the shade gives the UOM (one: set and locked, several: a choice). The
/// segments are joined into the JDE 2nd item number ([getItemNumber]:
/// article padded to 7, UOM to 5, then shade) and sent. The quantity is not
/// sent: it is compared with the answer, and only whether it is available
/// is shown, never the stock itself. The header is drawn with the current
/// theme's backdrop.
class StockCheckDialog extends StatefulWidget {
  const StockCheckDialog({super.key});

  @override
  State<StockCheckDialog> createState() => _StockCheckDialogState();
}

enum _Outcome { none, available, short, failed }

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

  final rxOutcome = _Outcome.none.obs;
  num _requested = 0;
  String _checkedItem = '';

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

    // A changed input makes the last answer stale.
    _workers = [
      for (final rx in [rxArticle, rxShade, rxUomWithDesc, rxQuantity])
        ever(rx, (_) => rxOutcome.value = _Outcome.none),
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

  String get _itemNumber => getItemNumber(
        article: rxArticle.value.trim(),
        uom: _uom,
        shade: rxShade.value.trim(),
      );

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

  Future<void> _check() async {
    rxShowErrors.value = true;

    if (rxArticle.value.trim().isEmpty ||
        rxShade.value.trim().isEmpty ||
        _uom.isEmpty ||
        !_quantityIsValid) {
      return;
    }

    final itemNumber = _itemNumber;
    final requested = num.parse(rxQuantity.value.trim());

    final stock = await Api.checkBranchStock(
      itemNumber: itemNumber,
      branchPlant: mtsBranchPlant,
    );

    if (!mounted) return;

    _requested = requested;
    _checkedItem = itemNumber;
    rxOutcome.value = stock == null
        ? _Outcome.failed
        : stock.available >= requested
            ? _Outcome.available
            : _Outcome.short;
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
    rxOutcome.value = _Outcome.none;
    _requested = 0;
    _checkedItem = '';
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
                    const SizedBox(height: 8),
                    Obx(() => _ItemPreview(itemNumber: _itemNumber)),
                    const SizedBox(height: 16),
                    Obx(
                      () => rxOutcome.value == _Outcome.none
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _ResultCard(
                                outcome: rxOutcome.value,
                                requested: _requested,
                                itemNumber: _checkedItem,
                              ),
                            ),
                    ),
                    const _CustomerCareNote(),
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
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            'Close',
                            style: TextStyle(color: VardhmanColors.darkGrey),
                          ),
                        ),
                        const SizedBox(width: 12),
                        PrimaryButton(
                          text: 'Check Stock',
                          iconData: Icons.inventory_2_outlined,
                          onPressed: _check,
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
                  Text(
                    'STOCK CHECK',
                    style: TextStyle(
                      color: Colors.white.withAlpha(180),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'MTS Plant · $mtsBranchPlant',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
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

/// The item number as it will be sent, spaces shown as dots.
class _ItemPreview extends StatelessWidget {
  const _ItemPreview({required this.itemNumber});

  final String itemNumber;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: VardhmanColors.dividerGrey.withAlpha(120),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Text(
            'Item number',
            style: TextStyle(fontSize: 12, color: VardhmanColors.darkGrey),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SelectableText(
              itemNumber.trim().isEmpty ? '—' : itemNumber.replaceAll(' ', '·'),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: VardhmanColors.darkGrey,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.outcome,
    required this.requested,
    required this.itemNumber,
  });

  final _Outcome outcome;
  final num requested;
  final String itemNumber;

  @override
  Widget build(BuildContext context) {
    final quantity = requested == requested.roundToDouble()
        ? requested.toInt().toString()
        : requested.toString();

    final (Color color, IconData icon, String title, String detail) =
        switch (outcome) {
      _Outcome.available => (
          VardhmanColors.green,
          Icons.check_circle_rounded,
          'Yes, $quantity is available',
          'The requested quantity of ${itemNumber.trim()} is available at '
              'MTS.',
        ),
      _Outcome.short => (
          VardhmanColors.error,
          Icons.cancel_rounded,
          'Requested quantity not available',
          '$quantity of ${itemNumber.trim()} is not available at MTS.',
        ),
      _ => (
          VardhmanColors.orange,
          Icons.error_outline_rounded,
          'Could not check stock',
          'No stock found for ${itemNumber.trim()} at MTS, or the service '
              'did not respond. Check the details and retry.',
        ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        border: Border.all(color: color, width: 1.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: TextStyle(
                    color: VardhmanColors.darkGrey,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerCareNote extends StatelessWidget {
  const _CustomerCareNote();

  @override
  Widget build(BuildContext context) {
    final color = VardhmanColors.darkGrey;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: VardhmanColors.lightBlue,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.support_agent_rounded, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  const TextSpan(
                    text: 'Note: ',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const TextSpan(
                    text: 'Please inform the required quantity to Customer '
                        'Care so they can block it for you.',
                  ),
                ],
                style: TextStyle(color: color, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
