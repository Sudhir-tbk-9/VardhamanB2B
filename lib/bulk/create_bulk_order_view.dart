import 'package:data_table_2/data_table_2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/common/clear_drafts.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/new_order_date_field.dart';
import 'package:vardhman_b2b/common/order_detail_cell.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/ship_to_selector.dart';
import 'package:vardhman_b2b/common/catalog_search_field.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/bulk/bulk_entry_controller.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:vardhman_b2b/common/direct_delivery_tc_box.dart';
import 'package:vardhman_b2b/common/form_section.dart';
import 'package:vardhman_b2b/common/order_form_title.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/common/adaptive_row.dart';
import 'package:vardhman_b2b/common/table_header.dart';
import 'package:vardhman_b2b/common/light_sources.dart';

class CreateBulkOrderView extends StatelessWidget {
  const CreateBulkOrderView({super.key});

  @override
  Widget build(BuildContext context) {
    final bulkEntryController = Get.find<BulkEntryController>();

    final OrderReviewController orderReviewController =
        Get.find<OrderReviewController>();

    return Column(
        children: <Widget>[
          HeaderView(
            elevation: 4,
            // Slim: leaves the form room to fit without scrolling.
            dense: true,
            leading: SecondaryButton(
              wait: false,
              iconData: Icons.arrow_back_ios_new,
              text: 'Back',
              onPressed: () async {
                Get.back();
              },
            ),
            title: OrderFormTitle(
              icon: Icons.inventory_2_outlined,
              title: 'New Bulk Order',
            ),
            trailing: DefaultTextStyle(
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
              child: Obx(
                () => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Only once the draft has lines: deletes this draft
                    // order's lines and clears the form; the screen stays.
                    if (bulkEntryController.rxBulkOrderLines.isNotEmpty) ...[
                      ClearDraftsButton(
                        text: 'Clear Draft',
                        orderType: 'BK',
                        orderNumber: bulkEntryController.orderNumber,
                        confirmTitle: 'Clear this draft?',
                        confirmMessage: 'This draft order and its '
                            '${bulkEntryController.rxBulkOrderLines.length} line(s) will be '
                            'deleted.',
                        // The modal stays open: its lines are gone (the draft is
                        // deleted) and the form is cleared, as with Clear Inputs.
                        onCleared: () {
                          bulkEntryController.clearAllInputs(skipHashCodes: [
                            bulkEntryController.rxRequestedDate.hashCode,
                          ]);

                          bulkEntryController.rxSelectedBulkOrderLines.clear();
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    PrimaryButton(
                text: 'Submit Order',
                onPressed: bulkEntryController.rxBulkOrderLines.isEmpty
                    ? null
                    : () async {
                        Get.dialog(
                          AlertDialog(
                            title: Text('Vardhman B2B Terms and Conditions'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ship To',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: VardhmanColors.darkGrey,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: 420,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: VardhmanColors.dividerGrey,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    orderReviewController.shipToDisplay,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'By submitting you agree to our Terms and Conditions',
                                ),
                              ],
                            ),
                            actions: <Widget>[
                              SecondaryButton(
                                text: 'Cancel',
                                onPressed: () async {
                                  Get.back();
                                },
                              ),
                              PrimaryButton(
                                text: 'Submit',
                                onPressed: () async {
                                  await bulkEntryController.submitOrder();

                                  Get.back();
                                },
                              ),
                            ],
                          ),
                        );
                      },
              ),
                  ],
                ),
              ),
            ),
          ),
          const ShipToBar(),
          // The form takes the height it needs, so it does not scroll; the
          // lines table below gets the rest. Only a window too short for the
          // form and a few lines makes it scroll.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: formMaxHeight(context),
            ),
            child: SingleChildScrollView(
              child: Container(
                color: Colors.white,
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: LayoutBuilder(
                  // Obx: the form is built here, outside the screen's Obx, so
                  // fields enabled by other fields (Shade after Article, UOM
                  // after Shade) would otherwise never update.
                  builder: (context, constraints) => Obx(() {
                    final actions = FormActionsBar(
                      child: AdaptiveRow(
                        narrowLayout: NarrowLayout.wrap,
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          RichText(
                            text: TextSpan(
                              text: '*',
                              style: TextStyle(
                                color: Colors.red,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                              children: [
                                TextSpan(
                                  text: ' required field',
                                  style: TextStyle(
                                    color: VardhmanColors.darkGrey,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              ],
                            ),
                          ),
                          SecondaryButton(
                            wait: false,
                            text: 'Clear Inputs',
                            onPressed: !bulkEntryController.canClearInputs
                                ? null
                                : () async {
                                    // The Expected Delivery Date stays.
                                    bulkEntryController.clearAllInputs(
                                      skipHashCodes: [
                                        bulkEntryController
                                            .rxRequestedDate.hashCode,
                                      ],
                                    );

                                    bulkEntryController.rxSelectedBulkOrderLines
                                        .clear();
                                  },
                          ),
                          PrimaryButton(
                            text: 'Add Line',
                            onPressed: bulkEntryController
                                    .rxSelectedBulkOrderLines.isNotEmpty
                                ? null
                                : () async {
                                    bulkEntryController.addBulkOrderLine();
                                  },
                          ),
                          PrimaryButton(
                            text: 'Update',
                            onPressed: bulkEntryController
                                        .rxSelectedBulkOrderLines.length ==
                                    1
                                ? () async {
                                    bulkEntryController.updateBulkOrderLine();
                                  }
                                : null,
                          ),
                          PrimaryButton(
                            text: 'Delete',
                            onPressed: bulkEntryController
                                    .rxSelectedBulkOrderLines.isEmpty
                                ? null
                                : () async {
                                    bulkEntryController.deleteSelectedLines();
                                  },
                          ),
                          SecondaryButton(
                            text: 'Sample Excel',
                            onPressed: () async {
                              final ByteData data = await rootBundle
                                  .load('assets/Stitch Connect Orders.xlsx');

                              final Uint8List bytes = data.buffer.asUint8List();

                              await FileSaver.instance.saveFile(
                                name: 'Stitch Connect Orders',
                                bytes: bytes,
                                ext: 'xlsx',
                                mimeType: MimeType.microsoftExcel,
                              );
                            },
                          ),
                          SecondaryButton(
                            text: 'Import Excel',
                            onPressed: bulkEntryController.importExcel,
                          ),
                        ],
                      ),
                    );

                    return AdaptiveRow(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Spacer(),
                        Expanded(
                          flex: 4,
                          child: FormSection(
                            title: 'Order & Buyer',
                            icon: Icons.assignment_outlined,
                            child: Column(
                              children: <Widget>[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: NewOrderTextField(
                                        isRequired: true,
                                        hasError:
                                            bulkEntryController.poNumberHasError,
                                        labelText: 'PO Number',
                                        minLines: 1,
                                        rxString: bulkEntryController.rxPoNumber,
                                        inputFormatters: [capitalFormatter],
                                      ),
                                    ),
                                    SizedBox(
                                      width: 4,
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: NewOrderTextField(
                                        isEnabled: false,
                                        labelText: 'Upload PO Document',
                                        rxString:
                                            bulkEntryController.rxPoFileName,
                                        hintText: 'no file chosen',
                                        trailingWidget: bulkEntryController
                                                .rxPoFileName.isEmpty
                                            ? SecondaryButton(
                                                wait: false,
                                                text: 'Choose File',
                                                onPressed: () async {
                                                  final FilePickerResult?
                                                      filePickerResult =
                                                      await FilePicker.platform
                                                          .pickFiles(
                                                    type: FileType.custom,
                                                    allowedExtensions: [
                                                      'pdf',
                                                      'xlsx'
                                                    ],
                                                    withData: true,
                                                    readSequential: true,
                                                  );

                                                  if (filePickerResult != null) {
                                                    final file = filePickerResult
                                                        .files.single;

                                                    bulkEntryController
                                                        .rxPoFileName
                                                        .value = file.name;

                                                    bulkEntryController
                                                        .rxPoFileBytes
                                                        .value = file.bytes;
                                                  }
                                                },
                                              )
                                            : SecondaryButton(
                                                wait: false,
                                                iconData: Icons.clear,
                                                text: '',
                                                onPressed: () async {
                                                  bulkEntryController
                                                      .rxPoFileName.value = '';

                                                  bulkEntryController
                                                      .rxPoFileBytes.value = null;
                                                },
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                                CatalogSearchField(
                                  isRequired: true,
                                  labelText: 'Merchandiser',
                                  rxString: bulkEntryController.rxMerchandiser,
                                  searchList: bulkEntryController.rxMerchandisers,
                                  waitForItems: bulkEntryController.waitForMerchandisers,
                                  readSearchList: () => bulkEntryController.rxMerchandisers,
                                  shouldEnforceList: false,
                                  hasError:
                                      bulkEntryController.merchandiserHasError,
                                  inputFormatters: [capitalFormatter],
                                ),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: CatalogSearchField(
                                        hasError:
                                            bulkEntryController.buyerNameHasError,
                                        labelText: 'Buyer',
                                        isRequired: true,
                                        rxString: bulkEntryController.rxBuyerName,
                                        searchList:
                                            bulkEntryController.buyerNames,
                                        waitForItems: bulkEntryController.waitForBuyers,
                                        readSearchList: () => bulkEntryController.buyerNames,
                                        inputFormatters: [capitalFormatter],
                                      ),
                                    ),
                                    if (bulkEntryController.isOtherBuyer) ...[
                                      SizedBox(
                                        width: 4,
                                      ),
                                      Expanded(
                                        child: NewOrderTextField(
                                          hasError: bulkEntryController
                                              .otherBuyerNameHasError,
                                          labelText: 'Name',
                                          isRequired: true,
                                          rxString: bulkEntryController
                                              .rxOtherBuyerName,
                                          inputFormatters: [capitalFormatter],
                                        ),
                                      ),
                                    ]
                                  ],
                                ),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: CatalogSearchField(
                                        isSearchboxEnabled: false,
                                        hasError: bulkEntryController
                                            .firstLightSourceHasError,
                                        isRequired: true,
                                        isEnabled: bulkEntryController
                                            .isLightSource1Enabled,
                                        labelText: 'Light Source 1',
                                        rxString: bulkEntryController
                                            .rxFirstLightSource,
                                        searchList:
                                            bulkEntryController.firstLightSources,
                                        inputFormatters: [capitalFormatter],
                                      ),
                                    ),
                                    SizedBox(
                                      width: 4,
                                    ),
                                    Expanded(
                                      child: CatalogSearchField(
                                        isSearchboxEnabled: false,
                                        isEnabled: bulkEntryController
                                            .isLightSource2Enabled,
                                        labelText: 'Light Source 2',
                                        rxString: bulkEntryController
                                            .rxSecondLightSource,
                                        searchList: bulkEntryController
                                            .secondLightSources,
                                        inputFormatters: [capitalFormatter],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 10,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              AdaptiveRow(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Spacer(),
                                  Expanded(
                                    flex: 4,
                                    child: FormSection(
                                      title: 'Article & Shade',
                                      icon: Icons.category_outlined,
                                      child: Column(
                                        children: <Widget>[
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                flex: 2,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  hasError: bulkEntryController
                                                      .articleHasError,
                                                  labelText: 'Article',
                                                  onChanged: bulkEntryController
                                                      .onArticlePicked,
                                                  isRequired: true,
                                                  rxString: bulkEntryController
                                                      .rxArticle,
                                                  searchList: bulkEntryController
                                                      .uniqueFilteredArticles,
                                                  waitForItems: bulkEntryController
                                                      .catalogController
                                                      .waitForOrderItems,
                                                  readSearchList: () =>
                                                      bulkEntryController
                                                          .uniqueFilteredArticles,
                                                ),
                                              ),
                                              SizedBox(
                                                width: 4,
                                              ),
                                              Expanded(
                                                flex: 3,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  hasError: bulkEntryController
                                                      .shadeHasError,
                                                  labelText: 'Shade',
                                                  onChanged: bulkEntryController
                                                      .onShadePicked,
                                                  isRequired: true,
                                                  isEnabled: bulkEntryController
                                                      .rxArticle.isNotEmpty,
                                                  rxString:
                                                      bulkEntryController.rxShade,
                                                  dropdownKey: bulkEntryController
                                                      .shadeDropdownKey,
                                                  searchList: bulkEntryController
                                                      .rxShades,
                                                  waitForItems:
                                                      bulkEntryController
                                                          .waitForShades,
                                                  // The article's shades, or a typed
                                                  // shade JDE has (any article);
                                                  // random text: "No record found".
                                                  shouldEnforceList: false,
                                                  acceptsTyped: bulkEntryController
                                                      .isTypedShadeInJde,
                                                  emptyText: 'No record found',
                                                ),
                                              ),
                                            ],
                                          ),
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                flex: 2,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  isEnabled: false,
                                                  labelText: 'Ticket',
                                                  rxString: bulkEntryController
                                                      .rxTicket,
                                                  searchList: [],
                                                ),
                                              ),
                                              SizedBox(
                                                width: 4,
                                              ),
                                              Expanded(
                                                flex: 3,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  labelText: 'Brand',
                                                  rxString:
                                                      bulkEntryController.rxBrand,
                                                  searchList: [],
                                                  isEnabled: false,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                flex: 2,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  labelText: 'Tex',
                                                  isEnabled: false,
                                                  rxString:
                                                      bulkEntryController.rxTex,
                                                  searchList: [],
                                                ),
                                              ),
                                              SizedBox(
                                                width: 4,
                                              ),
                                              Expanded(
                                                flex: 3,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  isEnabled: false,
                                                  labelText: 'Substrate',
                                                  rxString: bulkEntryController
                                                      .rxSubstrate,
                                                  searchList: [],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Spacer(),
                                  Expanded(
                                    flex: 4,
                                    child: FormSection(
                                      title: 'Line Details',
                                      icon: Icons.tune,
                                      child: Column(
                                        children: <Widget>[
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  isRequired: true,
                                                  hasError: bulkEntryController
                                                      .uomHasError,
                                                  // Article -> Shade -> UOM: UOM follows
                                                  // from the shade (Sno 14).
                                                  isEnabled:
                                                      !bulkEntryController.rxUomLocked.value &&
                                                          (bulkEntryController.rxShade
                                                                  .isNotEmpty ||
                                                              bulkEntryController.rxUom
                                                                  .isNotEmpty),
                                                  dropdownKey: bulkEntryController
                                                      .uomDropdownKey,
                                                  labelText: 'UOM',
                                                  rxString: bulkEntryController
                                                      .rxUomWithDesc,
                                                  searchList: bulkEntryController
                                                      .uomChoices
                                                      .map(
                                                    (uom) {
                                                      return '$uom - ${orderReviewController.getUomDescription(uom)}';
                                                    },
                                                  ).toList(),
                                                ),
                                              ),
                                              SizedBox(
                                                width: 4,
                                              ),
                                              Expanded(
                                                child: NewOrderTextField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  labelText: 'Style No./Part No.',
                                                  rxString:
                                                      bulkEntryController.rxColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: NewOrderTextField(
                                                  labelText: 'Quantity',
                                                  isRequired: true,
                                                  // A Stock Check line keeps
                                                  // the quantity checked.
                                                  isEnabled: !bulkEntryController
                                                      .isQuantityLocked,
                                                  maxLength: 10,
                                                  rxString: bulkEntryController
                                                      .rxQuantity,
                                                  hasError: bulkEntryController
                                                      .quantityHasError,
                                                  inputFormatters: [
                                                    FilteringTextInputFormatter
                                                        .allow(
                                                      RegExp(r'^[1-9]\d*'),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              SizedBox(
                                                width: 4,
                                              ),
                                              Expanded(
                                                child: NewOrderDateField(
                                                  labelText: 'Expected Delivery Date',
                                                  rxDate: bulkEntryController
                                                      .rxRequestedDate,
                                                  hintText: 'select',
                                                  firstDate: earliestEdd,
                                                ),
                                              ),
                                            ],
                                          ),
                                          // TC beside Unit Price rather than
                                          // under it: a row of its own made
                                          // the form scroll.
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Expanded(
                                                child: NewOrderTextField(
                                                  labelText: 'Unit Price',
                                                  isEnabled: false,
                                                  rxString: bulkEntryController
                                                      .rxUnitPrice,
                                                ),
                                              ),
                                              // Only for an article with an
                                              // "R" in it.
                                              if (bulkEntryController
                                                  .offersTc) ...[
                                                SizedBox(
                                                  width: 4,
                                                ),
                                                Expanded(
                                                  child: DirectDeliveryTcBox(
                                                    controller:
                                                        bulkEntryController,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Spacer(),
                                ],
                              ),
                              SizedBox(
                                height: 24,
                              ),
                              actions,
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ),
          Expanded(
            // Its own Obx: adding or selecting a line rebuilds the table
            // only, not the form above it.
            child: Obx(
              () => DataTable2(
              isHorizontalScrollBarVisible: true,
              isVerticalScrollBarVisible: true,
              minWidth: 1720,
              columnSpacing: 0,
              showBottomBorder: true,
              border: TableBorder.symmetric(
                inside: BorderSide(color: VardhmanColors.darkGrey, width: 0.2),
                outside: BorderSide(color: VardhmanColors.darkGrey, width: 0.2),
              ),
              headingCheckboxTheme: CheckboxThemeData(
                fillColor: WidgetStatePropertyAll(Colors.white),
                checkColor: WidgetStatePropertyAll(VardhmanColors.red),
              ),
              datarowCheckboxTheme: CheckboxThemeData(
                fillColor: WidgetStatePropertyAll(Colors.white),
                checkColor: WidgetStatePropertyAll(VardhmanColors.red),
              ),
              dataTextStyle: TextStyle(
                color: VardhmanColors.darkGrey,
                fontSize: 13,
              ),
              checkboxHorizontalMargin: 0,
              horizontalMargin: 16,
              headingRowHeight: 60,
              dataRowHeight: 60,
              headingRowDecoration: TableHeader.decoration,
              headingTextStyle: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              columns: const [
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: '#'),
                  fixedWidth: 50,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Merchandiser'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Buyer'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Light Source'),
                  size: ColumnSize.M,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Article'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'UOM'),
                  size: ColumnSize.M,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Ticket'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Brand'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Tex'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Substrate'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Shade'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Style/Part No.'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Remark'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Quantity'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Expected Delivery Date'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Unit Price'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(
                      labelText: 'Total Pre-GST\nAmount in INR'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
              ],
              empty: Center(child: const Text('No Order Lines')),
              rows: bulkEntryController.bulkOrderLinesDescending.map(
                (bulkOrderLine) {
                  final index = bulkEntryController.rxBulkOrderLines
                      .indexOf(bulkOrderLine);

                  final uomDesc = orderReviewController
                      .getUomDescription(bulkOrderLine.uom);

                  final totalPrice =
                      bulkOrderLine.quantity * (bulkOrderLine.unitPrice ?? 0);

                  return DataRow(
                    color: index.isEven
                        ? WidgetStatePropertyAll(Colors.white)
                        : WidgetStatePropertyAll(
                            VardhmanColors.dividerGrey.withAlpha(128)),
                    selected: bulkEntryController.rxSelectedBulkOrderLines
                        .contains(bulkOrderLine),
                    onSelectChanged: (_) {
                      bulkEntryController.selectBulkOrderLine(bulkOrderLine);
                    },
                    cells: [
                      DataCell(
                        OrderDetailCell(
                          cellText: (index + 1).toString(),
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.merchandiser,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.buyer,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.lightSourcesText,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.article,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: "${bulkOrderLine.uom} - $uomDesc",
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.ticket,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.brand,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.tex,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.substrate,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.shade,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.colorName,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.remark,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.quantity.toString(),
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: bulkOrderLine.requestedDate == null
                              ? ''
                              : DateFormat('d MMM yyyy')
                                  .format(bulkOrderLine.requestedDate!),
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText:
                              bulkOrderLine.unitPrice?.toStringAsFixed(2) ?? '',
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: totalPrice > 0
                              ? totalPrice.toStringAsFixed(2)
                              : '',
                        ),
                      ),
                    ],
                  );
                },
              ).toList(),
            ),
            ),
          ),
        ],
    );
  }
}
