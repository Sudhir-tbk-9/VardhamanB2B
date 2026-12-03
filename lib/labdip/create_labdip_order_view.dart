import 'package:data_table_2/data_table_2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/common/clear_drafts.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/order_detail_cell.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/ship_to_selector.dart';
import 'package:vardhman_b2b/common/catalog_search_field.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/labdip/labdip_entry_controller.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:vardhman_b2b/common/form_section.dart';
import 'package:vardhman_b2b/common/order_form_title.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/common/adaptive_row.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/table_header.dart';
import 'package:vardhman_b2b/common/light_sources.dart';

class CreateLabdipOrderView extends StatelessWidget {
  const CreateLabdipOrderView({super.key});

  @override
  Widget build(BuildContext context) {
    final labdipEntryController = Get.find<LabdipEntryController>();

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
              icon: Icons.palette_outlined,
              title: 'New Labdip Order',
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
                    if (labdipEntryController.rxLabdipOrderLines.isNotEmpty) ...[
                      ClearDraftsButton(
                        text: 'Clear Draft',
                        orderType: 'LD',
                        orderNumber: labdipEntryController.orderNumber,
                        confirmTitle: 'Clear this draft?',
                        confirmMessage: 'This draft order and its '
                            '${labdipEntryController.rxLabdipOrderLines.length} line(s) will be '
                            'deleted.',
                        // The modal stays open: its lines are gone (the draft is
                        // deleted) and the form is cleared, as with Clear Inputs.
                        onCleared: () {
                          labdipEntryController.clearAllInputs();

                          labdipEntryController.rxSelectedLabdipOrderLines.clear();
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    PrimaryButton(
                text: 'Submit Order',
                onPressed: labdipEntryController.rxLabdipOrderLines.isEmpty
                    ? null
                    : labdipEntryController.submitOrder,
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
                    // Same test as the AdaptiveRows below.
                    final isNarrow = constraints.maxWidth < Breakpoints.formRow;

                    final actions = FormActionsBar(
                      child: AdaptiveRow(
                        narrowLayout: NarrowLayout.wrap,
                        mainAxisAlignment: MainAxisAlignment.start,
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
                          Spacer(),
                          SecondaryButton(
                            wait: false,
                            text: 'Clear Inputs',
                            onPressed: !labdipEntryController.canClearInputs
                                ? null
                                : () async {
                                    labdipEntryController.clearAllInputs();

                                    labdipEntryController
                                        .rxSelectedLabdipOrderLines
                                        .clear();
                                  },
                          ),
                          Spacer(),
                          PrimaryButton(
                            text: 'Add Line',
                            onPressed: labdipEntryController
                                    .rxSelectedLabdipOrderLines.isNotEmpty
                                ? null
                                : () async {
                                    labdipEntryController.addLapdipOrderLine();
                                  },
                          ),
                          Spacer(),
                          PrimaryButton(
                            text: 'Update',
                            onPressed: labdipEntryController
                                        .rxSelectedLabdipOrderLines.length ==
                                    1
                                ? () async {
                                    labdipEntryController.updateLapdipOrderLine();
                                  }
                                : null,
                          ),
                          Spacer(),
                          PrimaryButton(
                            text: 'Delete',
                            onPressed: labdipEntryController
                                    .rxSelectedLabdipOrderLines.isEmpty
                                ? null
                                : () async {
                                    labdipEntryController.deleteSelectedLines();
                                  },
                          ),
                          Spacer(),
                        ],
                      ),
                    );

                    return AdaptiveRow(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Spacer(),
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
                                  Expanded(
                                    flex: 4,
                                    child: FormSection(
                                      title: 'Order & Buyer',
                                      icon: Icons.assignment_outlined,
                                      child: Column(
                                        children: <Widget>[
                                          CatalogSearchField(
                                            isRequired: true,
                                            labelText: 'Merchandiser',
                                            rxString: labdipEntryController
                                                .rxMerchandiser,
                                            searchList: labdipEntryController
                                                .rxMerchandisers,
                                            waitForItems: labdipEntryController.waitForMerchandisers,
                                            readSearchList: () => labdipEntryController.rxMerchandisers,
                                            shouldEnforceList: false,
                                            hasError: labdipEntryController
                                                .merchandiserHasError,
                                            inputFormatters: [capitalFormatter],
                                          ),
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  hasError: labdipEntryController
                                                      .buyerNameHasError,
                                                  labelText: 'Buyer',
                                                  isRequired: true,
                                                  rxString: labdipEntryController
                                                      .rxBuyerName,
                                                  searchList:
                                                      labdipEntryController
                                                          .buyerNames,
                                                  waitForItems: labdipEntryController.waitForBuyers,
                                                  readSearchList: () => labdipEntryController.buyerNames,
                                                ),
                                              ),
                                              if (labdipEntryController
                                                  .isOtherBuyer) ...[
                                                SizedBox(
                                                  width: 8,
                                                ),
                                                Expanded(
                                                  child: NewOrderTextField(
                                                    inputFormatters: [
                                                      capitalFormatter
                                                    ],
                                                    hasError: labdipEntryController
                                                        .otherBuyerNameHasError,
                                                    labelText: 'Name',
                                                    isRequired: true,
                                                    rxString:
                                                        labdipEntryController
                                                            .rxOtherBuyerName,
                                                  ),
                                                ),
                                              ]
                                            ],
                                          ),
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  isSearchboxEnabled: false,
                                                  hasError: labdipEntryController
                                                      .firstLightSourceHasError,
                                                  isRequired: true,
                                                  isEnabled: labdipEntryController
                                                      .isLightSource1Enabled,
                                                  labelText: 'Light Source 1',
                                                  rxString: labdipEntryController
                                                      .rxFirstLightSource,
                                                  searchList:
                                                      labdipEntryController
                                                          .firstLightSources,
                                                ),
                                              ),
                                              SizedBox(
                                                width: 8,
                                              ),
                                              Expanded(
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  isSearchboxEnabled: false,
                                                  isEnabled: labdipEntryController
                                                      .isLightSource2Enabled,
                                                  labelText: 'Light Source 2',
                                                  rxString: labdipEntryController
                                                      .rxSecondLightSource,
                                                  searchList:
                                                      labdipEntryController
                                                          .secondLightSources,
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
                                                  hasError: labdipEntryController
                                                      .articleHasError,
                                                  labelText: 'Article',
                                                  onChanged:
                                                      labdipEntryController
                                                          .onArticlePicked,
                                                  isRequired: true,
                                                  rxString: labdipEntryController
                                                      .rxArticle,
                                                  searchList:
                                                      labdipEntryController
                                                          .uniqueFilteredArticles,
                                                  waitForItems:
                                                      labdipEntryController
                                                          .catalogController
                                                          .waitForOrderItems,
                                                  readSearchList: () =>
                                                      labdipEntryController
                                                          .uniqueFilteredArticles,
                                                ),
                                              ),
                                              SizedBox(width: 8),
                                              Expanded(
                                                flex: 3,
                                                child: CatalogSearchField(
                                                  inputFormatters: [capitalFormatter],
                                                  hasError:
                                                      labdipEntryController.shadeHasError,
                                                  labelText: 'Shade',
                                                  onChanged:
                                                      labdipEntryController.onShadePicked,
                                                  isRequired: true,
                                                  isEnabled: labdipEntryController
                                                      .rxArticle.isNotEmpty,
                                                  rxString: labdipEntryController.rxShade,
                                                  dropdownKey: labdipEntryController
                                                      .shadeDropdownKey,
                                                  searchList:
                                                      labdipEntryController.rxShades,
                                                  waitForItems:
                                                      labdipEntryController
                                                          .waitForShades,
                                                  // The article's shades, or a typed
                                                  // shade JDE has (any article);
                                                  // random text: "No record found".
                                                  shouldEnforceList: false,
                                                  acceptsTyped: labdipEntryController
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
                                                  rxString: labdipEntryController
                                                      .rxTicket,
                                                  searchList:
                                                      labdipEntryController
                                                          .uniqueFilteredTickets,
                                                ),
                                              ),
                                              SizedBox(width: 8),
                                              Expanded(
                                                flex: 3,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  labelText: 'Brand',
                                                  rxString: labdipEntryController
                                                      .rxBrand,
                                                  searchList:
                                                      labdipEntryController
                                                          .uniqueFilteredBrands,
                                                  waitForItems: labdipEntryController.catalogController.waitForOrderItems,
                                                  readSearchList: () => labdipEntryController.uniqueFilteredBrands,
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
                                                  rxString:
                                                      labdipEntryController.rxTex,
                                                  searchList:
                                                      labdipEntryController
                                                          .uniqueFilteredTexs,
                                                  waitForItems: labdipEntryController.catalogController.waitForOrderItems,
                                                  readSearchList: () => labdipEntryController.uniqueFilteredTexs,
                                                ),
                                              ),
                                              SizedBox(width: 8),
                                              Expanded(
                                                flex: 3,
                                                child: CatalogSearchField(
                                                  inputFormatters: [
                                                    capitalFormatter
                                                  ],
                                                  labelText: 'Substrate',
                                                  rxString: labdipEntryController
                                                      .rxSubstrate,
                                                  searchList: labdipEntryController
                                                      .uniqueFilteredSubstrates,
                                                  waitForItems: labdipEntryController.catalogController.waitForOrderItems,
                                                  readSearchList: () => labdipEntryController.uniqueFilteredSubstrates,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!isNarrow) ...[
                                SizedBox(
                                  height: 24,
                                ),
                                actions,
                              ],
                            ],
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
                                        hasError: labdipEntryController
                                            .uomHasError,
                                        // Article -> Shade -> UOM: UOM follows
                                        // from the shade (Sno 14).
                                        isEnabled:
                                            !labdipEntryController.rxUomLocked.value &&
                                                (labdipEntryController.rxShade
                                                        .isNotEmpty ||
                                                    labdipEntryController.rxUom
                                                        .isNotEmpty),
                                        dropdownKey: labdipEntryController
                                            .uomDropdownKey,
                                        labelText: 'UOM',
                                        rxString: labdipEntryController
                                            .rxUomWithDesc,
                                        searchList:
                                            labdipEntryController
                                                .uomChoices
                                                .map(
                                          (uom) {
                                            return '$uom - ${orderReviewController.getUomDescription(uom)}';
                                          },
                                        ).toList(),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 8,
                                    ),
                                    Expanded(
                                      child: NewOrderTextField(
                                        inputFormatters: [capitalFormatter],
                                        hasError:
                                            labdipEntryController.colorHasError,
                                        labelText: 'Color Name',
                                        rxString: labdipEntryController.rxColor,
                                        isRequired:
                                            labdipEntryController.isSwatchShade,
                                        isEnabled:
                                            labdipEntryController.isSwatchShade,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: NewOrderTextField(
                                        labelText: 'L',
                                        // SWT shades only.
                                        isEnabled:
                                            labdipEntryController.isLEnabled,
                                        rxString: labdipEntryController.rxL,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'^-?\d*\.?\d*'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(
                                      width: 8,
                                    ),
                                    Expanded(
                                      child: NewOrderTextField(
                                        labelText: 'A',
                                        hasError:
                                            labdipEntryController.rxAHasError,
                                        isEnabled:
                                            labdipEntryController.isAEnabled,
                                        isRequired:
                                            labdipEntryController.rxL.isNotEmpty,
                                        rxString: labdipEntryController.rxA,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'^-?\d*\.?\d*'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(
                                      width: 8,
                                    ),
                                    Expanded(
                                      child: NewOrderTextField(
                                        labelText: 'B',
                                        hasError:
                                            labdipEntryController.rxBHasError,
                                        isEnabled:
                                            labdipEntryController.isBEnabled,
                                        isRequired:
                                            labdipEntryController.rxA.isNotEmpty,
                                        rxString: labdipEntryController.rxB,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'^-?\d*\.?\d*'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: NewOrderTextField(
                                        isEnabled: false,
                                        labelText:
                                            'File Upload (QTX/XML Files Only)',
                                        rxString:
                                            labdipEntryController.rxFileName,
                                        hintText: 'no file chosen',
                                        trailingWidget: labdipEntryController
                                                .rxFileName.isEmpty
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
                                                      'qtx',
                                                      'xml'
                                                    ],
                                                    withData: true,
                                                    readSequential: true,
                                                  );

                                                  if (filePickerResult != null) {
                                                    final file = filePickerResult
                                                        .files.single;

                                                    labdipEntryController
                                                        .rxFileName
                                                        .value = file.name;

                                                    labdipEntryController
                                                        .rxFileBytes
                                                        .value = file.bytes;
                                                  }
                                                },
                                              )
                                            : SecondaryButton(
                                                wait: false,
                                                iconData: Icons.clear,
                                                text: '',
                                                onPressed: () async {
                                                  labdipEntryController
                                                      .rxFileName.value = '';

                                                  labdipEntryController
                                                      .rxFileBytes.value = null;
                                                },
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                                NewOrderTextField(
                                  labelText: 'Remark',
                                  inputFormatters: [capitalFormatter],
                                  rxString: labdipEntryController.rxRemark,
                                  maxLength: remarkMaxLength,
                                  showLength: true,
                                  hintText:
                                      'Mention Request Type, End Use....etc',
                                ),
                              ],
                            ),
                          ),
                        ),
                        Spacer(),
                        if (isNarrow) ...[
                          const SizedBox(height: 16),
                          actions,
                        ],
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
                    headingRowAlignment: MainAxisAlignment.end),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Merchandiser'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Buyer'),
                  size: ColumnSize.M,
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
                  label: OrderDetailColumnLabel(labelText: 'Color'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'LAB'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'QTX/XML File'),
                  size: ColumnSize.S,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
                DataColumn2(
                  label: OrderDetailColumnLabel(labelText: 'Remark'),
                  size: ColumnSize.M,
                  headingRowAlignment: MainAxisAlignment.end,
                ),
              ],
              empty: Center(child: const Text('No Order Lines')),
              rows: labdipEntryController.labdipOrderLinesDescending.map(
                (labdipOrderLine) {
                  final index = labdipEntryController.rxLabdipOrderLines
                      .indexOf(labdipOrderLine);

                  final uomDesc = orderReviewController
                      .getUomDescription(labdipOrderLine.uom);

                  return DataRow(
                    color: index.isEven
                        ? WidgetStatePropertyAll(Colors.white)
                        : WidgetStatePropertyAll(
                            VardhmanColors.dividerGrey.withAlpha(128)),
                    selected: labdipEntryController.rxSelectedLabdipOrderLines
                        .contains(labdipOrderLine),
                    onSelectChanged: (_) {
                      labdipEntryController
                          .selectLabdipOrderLine(labdipOrderLine);
                    },
                    cells: [
                      DataCell(
                        OrderDetailCell(
                          cellText: (index + 1).toString(),
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.merchandiser,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.buyer,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.lightSourcesText,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.article,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: "${labdipOrderLine.uom} - $uomDesc",
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.ticket,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.brand,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.tex,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.substrate,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.shade,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.colorName,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.lab,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.qtxFileName,
                        ),
                      ),
                      DataCell(
                        OrderDetailCell(
                          cellText: labdipOrderLine.remark,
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
