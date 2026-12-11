import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/common/put_order_controller.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/bulk/bulk_entry_controller.dart';
import 'package:vardhman_b2b/bulk/create_bulk_order_view.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/catalog_search_field.dart';
import 'package:vardhman_b2b/common/direct_delivery_tc_box.dart';
import 'package:vardhman_b2b/common/new_order_date_field.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/ship_to_selector.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/segment/order_entry_dialog.dart';

/// Order of the item checked in Stock Check, in two steps as a Reorder:
/// first this modal, on the theme backdrop, with the item (Article, Shade,
/// UOM, Quantity and what follows from them: Ticket, Brand, Tex,
/// Substrate, Unit Price) locked and the order fields (Ship-To,
/// Merchandiser, PO Number and file, Buyer, Light Sources, Style No.,
/// Expected Delivery Date, TC) to fill in. Continue adds the line to a new
/// Bulk draft order ([orderNumber]) and opens it in the New Bulk Order
/// screen, to add more lines and submit. The modal works on that screen's
/// [BulkEntryController], so the line is checked and saved as Add Line
/// would.
Future<void> openStockCheckOrder({
  required int orderNumber,
  required String article,
  required String uom,
  required String shade,
  required String quantity,
}) async {
  if (Get.isRegistered<BulkEntryController>()) {
    Get.delete<BulkEntryController>();
  }

  putOrderController(BulkEntryController(orderNumber: orderNumber))
      .prefillFromStockCheck(
    article: article,
    uom: uom,
    shade: shade,
    quantity: quantity,
  );

  final continued = await Get.dialog<bool>(
    const _StockOrderDialog(),
    barrierDismissible: false,
  );

  if (continued != true) {
    // Cancelled: nothing was saved.
    if (Get.isRegistered<BulkEntryController>()) {
      Get.delete<BulkEntryController>();
    }

    return;
  }

  Get.dialog(
    const OrderEntryDialog(
      child: CreateBulkOrderView(),
    ),
  );

  toastification.show(
    autoCloseDuration: const Duration(seconds: 6),
    primaryColor: VardhmanColors.green,
    title: Text('$article / $shade added to the order'),
    description: const Text('Add more lines with the form, then submit.'),
  );
}

class _StockOrderDialog extends StatefulWidget {
  const _StockOrderDialog();

  @override
  State<_StockOrderDialog> createState() => _StockOrderDialogState();
}

class _StockOrderDialogState extends State<_StockOrderDialog> {
  final _controller = Get.find<BulkEntryController>();

  final rxIsContinuing = false.obs;

  static const _maxWidth = 1100.0;

  Future<void> _continue() async {
    rxIsContinuing.value = true;

    try {
      final added = await _controller.addBulkOrderLine(fromStockCheck: true);

      if (!mounted) return;

      if (added) {
        Navigator.of(context).pop(true);
      } else if (_controller.inputsInError.isNotEmpty) {
        toastification.show(
          autoCloseDuration: const Duration(seconds: 4),
          primaryColor: VardhmanColors.red,
          title: const Text('Please fill all the required fields'),
        );
      }
    } finally {
      rxIsContinuing.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final variant = ThemeVariants.current;

    final screen = MediaQuery.sizeOf(context);

    final isCompact = context.isCompact;

    return AdaptiveDialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: variant.accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width:
            isCompact ? screen.width : math.min(screen.width - 80, _maxWidth),
        child: ThemeBackdrop(
          variant: variant,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Obx(() => _heading(isContinuing: rxIsContinuing.value)),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Obx(_body),
                ),
              ),
              Obx(() => _footer(isContinuing: rxIsContinuing.value)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading({required bool isContinuing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 14),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(46),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withAlpha(120)),
            ),
            child: const Icon(
              Icons.shopping_cart_checkout_rounded,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'PLACE ORDER · BULK',
                  style: TextStyle(
                    color: Colors.white.withAlpha(190),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'From Stock Check',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Article, Shade, UOM and Quantity come from Stock Check. '
                  'Fill in the order details.',
                  style: TextStyle(
                    color: Colors.white.withAlpha(210),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            color: Colors.white,
            icon: const Icon(Icons.close),
            onPressed:
                isContinuing ? null : () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final c = _controller;

    final isContinuing = rxIsContinuing.value;

    final isEnabled = !isContinuing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Panel(
          title: 'Order',
          icon: Icons.assignment_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: const ShipToBar(),
              ),
              _FieldsRow(
                flexes: const [2, 2, 3],
                children: <Widget>[
                  CatalogSearchField(
                    isRequired: true,
                    isEnabled: isEnabled,
                    labelText: 'Merchandiser',
                    rxString: c.rxMerchandiser,
                    searchList: c.rxMerchandisers.toList(),
                    waitForItems: c.waitForMerchandisers,
                    readSearchList: () => c.rxMerchandisers,
                    shouldEnforceList: false,
                    hasError: c.merchandiserHasError,
                    inputFormatters: [capitalFormatter],
                  ),
                  NewOrderTextField(
                    isRequired: true,
                    isEnabled: isEnabled,
                    hasError: c.poNumberHasError,
                    labelText: 'PO Number',
                    rxString: c.rxPoNumber,
                    inputFormatters: [capitalFormatter],
                  ),
                  NewOrderTextField(
                    isEnabled: false,
                    labelText: 'Upload PO Document',
                    hintText: 'no file chosen',
                    rxString: c.rxPoFileName,
                    trailingWidget: c.rxPoFileName.isEmpty
                        ? SecondaryButton(
                            wait: false,
                            text: 'Choose File',
                            onPressed: isContinuing ? null : _pickPoFile,
                          )
                        : SecondaryButton(
                            wait: false,
                            iconData: Icons.clear,
                            text: '',
                            onPressed: isContinuing
                                ? null
                                : () async {
                                    c.rxPoFileName.value = '';
                                    c.rxPoFileBytes.value = null;
                                  },
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Panel(
          title: 'Buyer',
          icon: Icons.person_outline_rounded,
          child: _FieldsRow(
            children: <Widget>[
              CatalogSearchField(
                hasError: c.buyerNameHasError,
                labelText: 'Buyer',
                isRequired: true,
                isEnabled: isEnabled,
                rxString: c.rxBuyerName,
                searchList: c.buyerNames,
                waitForItems: c.waitForBuyers,
                readSearchList: () => c.buyerNames,
                inputFormatters: [capitalFormatter],
              ),
              if (c.isOtherBuyer)
                NewOrderTextField(
                  hasError: c.otherBuyerNameHasError,
                  labelText: 'Name',
                  isRequired: true,
                  isEnabled: isEnabled,
                  rxString: c.rxOtherBuyerName,
                  inputFormatters: [capitalFormatter],
                ),
              CatalogSearchField(
                isSearchboxEnabled: false,
                hasError: c.firstLightSourceHasError,
                isRequired: true,
                isEnabled: isEnabled && c.isLightSource1Enabled,
                labelText: 'Light Source 1',
                rxString: c.rxFirstLightSource,
                searchList: c.firstLightSources,
                inputFormatters: [capitalFormatter],
              ),
              CatalogSearchField(
                isSearchboxEnabled: false,
                isEnabled: isEnabled && c.isLightSource2Enabled,
                labelText: 'Light Source 2',
                rxString: c.rxSecondLightSource,
                searchList: c.secondLightSources,
                inputFormatters: [capitalFormatter],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Panel(
          title: 'Item (from Stock Check)',
          icon: Icons.inventory_2_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _FieldsRow(
                flexes: const [2, 3, 3, 2],
                children: <Widget>[
                  _locked('Article', c.rxArticle),
                  _locked('Shade', c.rxShade),
                  _locked('UOM', c.rxUomWithDesc),
                  _locked('Quantity', c.rxQuantity),
                ],
              ),
              _FieldsRow(
                children: <Widget>[
                  _locked('Ticket', c.rxTicket),
                  _locked('Brand', c.rxBrand),
                  _locked('Tex', c.rxTex),
                  _locked('Substrate', c.rxSubstrate),
                  _locked('Unit Price', c.rxUnitPrice),
                ],
              ),
              _FieldsRow(
                children: <Widget>[
                  NewOrderTextField(
                    labelText: 'Style No./Part No.',
                    isEnabled: isEnabled,
                    rxString: c.rxColor,
                    inputFormatters: [capitalFormatter],
                  ),
                  NewOrderDateField(
                    labelText: 'Expected Delivery Date',
                    rxDate: c.rxRequestedDate,
                    hintText: 'select',
                    firstDate: earliestEdd,
                  ),
                  // Only for an article with an "R" in it.
                  if (c.offersTc)
                    // Under a blank label line as tall as the fields'
                    // labels, so the box lines up with their inputs.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // The box's own 4 px padding stands for the
                        // fields' top padding. RichText, as their labels
                        // are: no theme line height added.
                        RichText(
                          text: const TextSpan(
                            text: '',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        DirectDeliveryTcBox(controller: c),
                      ],
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Widget _locked(String label, RxString rxString) => NewOrderTextField(
        isEnabled: false,
        labelText: label,
        rxString: rxString,
      );

  Future<void> _pickPoFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'xlsx'],
      withData: true,
      readSequential: true,
    );

    if (result != null) {
      final file = result.files.single;

      _controller.rxPoFileName.value = file.name;
      _controller.rxPoFileBytes.value = file.bytes;
    }
  }

  Widget _footer({required bool isContinuing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Continue adds this line to a new Bulk order in the New Bulk '
              'Order screen, to add more lines and submit.',
              style: TextStyle(
                color: Colors.white.withAlpha(220),
                fontSize: 12,
              ),
            ),
          ),
          SecondaryButton(
            wait: false,
            text: 'Cancel',
            onPressed: isContinuing
                ? null
                : () async => Navigator.of(context).pop(false),
          ),
          const SizedBox(width: 8),
          PrimaryButton(
            iconData: Icons.arrow_forward,
            text: 'Continue',
            onPressed: isContinuing ? null : _continue,
          ),
        ],
      ),
    );
  }
}

/// A white card with a title on the theme backdrop.
class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.icon, required this.child});

  final String title;

  final IconData icon;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = VardhmanColors.darkGrey;

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(242),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(40),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

/// Fields side by side ([flexes], else equal shares); two per row when
/// there is not room for all of them.
class _FieldsRow extends StatelessWidget {
  const _FieldsRow({required this.children, this.flexes});

  final List<Widget> children;

  final List<int>? flexes;

  static const _minFieldWidth = 170.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget row(int from, int to) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var i = from; i < to; i++) ...[
                  if (i > from) const SizedBox(width: 4),
                  Expanded(
                    flex: flexes != null && i < flexes!.length ? flexes![i] : 1,
                    child: children[i],
                  ),
                ],
                // An odd last field keeps half the width.
                if (to - from == 1 && children.length > 1) ...[
                  const SizedBox(width: 4),
                  const Spacer(),
                ],
              ],
            );

        if (constraints.maxWidth >= _minFieldWidth * children.length) {
          return row(0, children.length);
        }

        return Column(
          children: <Widget>[
            for (var i = 0; i < children.length; i += 2)
              row(i, math.min(i + 2, children.length)),
          ],
        );
      },
    );
  }
}
