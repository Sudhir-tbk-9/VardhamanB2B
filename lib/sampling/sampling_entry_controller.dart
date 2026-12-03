import 'dart:typed_data';

import 'package:drift/drift.dart' as drift;
import 'package:dropdown_search/dropdown_search.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/common/shade_jde_check.dart';
import 'package:vardhman_b2b/common/shade_uom_lookup.dart';
import 'package:vardhman_b2b/api/buyer_info.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

class SamplingEntryController extends GetxController {
  final OrderReviewController orderReviewController = Get.find();

  final int orderNumber;

  final List<String> _otherLightSouces = [
    'D65',
    'TL84',
    'U35',
    'HORIZON',
    'INCA-A',
    'CWF',
    'UV',
    'U30',
  ];

  final List<RxString> inputsInError = <RxString>[].obs;

  final rxMerchandisers = <String>[].obs;

  final rxMerchandiser = ''.obs;

  final rxColor = ''.obs;

  final rxShade = ''.obs;

  final rxFileName = ''.obs;

  final rxFileBytes = Rxn<Uint8List>();

  final rxBuyerInfo = Rxn<BuyerInfo>();

  final rxBuyerName = ''.obs;

  final _rxBuyerCode = ''.obs;

  final rxFirstLightSource = ''.obs;

  final rxSecondLightSource = ''.obs;

  final rxOtherBuyerName = ''.obs;

  final rxSubstrate = ''.obs;

  final rxTicket = ''.obs;

  final rxTex = ''.obs;

  final rxArticle = ''.obs;

  final rxUom = ''.obs;

  final rxUomWithDesc = ''.obs;

  final rxBrand = ''.obs;

  final rxL = ''.obs;

  final rxA = ''.obs;

  final rxB = ''.obs;

  final rxRemark = ''.obs;

  final rxSamplingOrderLines = <DraftTableData>[].obs;

  final catalogController = Get.find<CatalogController>();

  final _rxBuyerInfos = <BuyerInfo>[].obs;

  /// The Buyers and Merchandisers being loaded (onInit).
  Future<void>? _buyersLoading;

  Future<void>? _merchandisersLoading;

  /// For the Buyer field opened before the buyers loaded: waits for them
  /// (the field shows its spinner) instead of showing "No record found".
  Future<void> waitForBuyers() => _waitForList(_buyersLoading, 'Buyers');

  /// For the Merchandiser field opened before the merchandisers loaded.
  Future<void> waitForMerchandisers() =>
      _waitForList(_merchandisersLoading, 'Merchandisers');

  static Future<void> _waitForList(Future<void>? loading, String what) async {
    try {
      await loading;
    } catch (e) {
      debugPrint('[LISTS] $what did not load: $e');
    }
  }

  final rxBillingType = 'Branch'.obs;

  final billingTypes = ['Branch', 'Plant'];

  final rxRequestType = ''.obs;

  final requestTypes = ['Stitching', 'Embroidery'];

  final rxEndUse = ''.obs;

  final rxShades = <String>[].obs;

  final endUseOptions = [
    "Active/sportswear",
    "Apparel",
    "Apparel Embroidery",
    "Apparel Knitted Outerwear",
    "Apparel Woven Outerwear",
    "Automotive",
    "Bag Making / Closing",
    "Bedding & Quilting",
    "Children/babywear",
    "Denim / jeans",
    "Embroidery - Comp.Multihead",
    "Embroidery - Multi Needles",
    "Embroidery - Non apparel",
    "END Use",
    "EP Fabrics and Knits",
    "Feminine Hygene",
    "Filtration",
    "Footwear",
    "Footwear - Sports",
    "Furniture & Upholstery",
    "Gloves-Indl. Safety",
    "Hand Bags",
    "Home Textiles",
    "Leather Apparel",
    "Leather Footwear",
    "Luggage",
    "Luggage, Handbags",
    "Made Ups",
    "Marine",
    "Miscellaneous- Speciality",
    "Miscellaneous-Apparel",
    "NonFR workwear/uniform",
    "Outdoor Goods",
    "Protective/FR Clothing",
    "Reseller/Distributor",
    "Saddlery",
    "Shoes & Upholestry",
    "Sports Goods",
    "Tea Bags",
    "Tents",
    "Terry Towels",
    "Travel Goods",
    "Tyre Cord",
    "Underwear/Intimates",
    "Wire & Cable",
  ];

  final skipShades = [
    'W32002',
    'W32001',
    'W32109',
    '001',
    '002',
    '012',
    '021',
    'BLACK',
    'NW',
    'WHITE',
  ];

  final rxSelectedSamplingOrderLines = <DraftTableData>[].obs;

  final Database _database = Get.find();

  final UserController _userController = Get.find(tag: 'userController');

  String get b2bOrderNumber => 'B2BL$orderNumber';

  SamplingEntryController({required this.orderNumber}) {
    _database.managers.draftTable
        .filter(
          (f) => f.soldTo.equals(
            _userController.rxUserDetail.value.soldToNumber,
          ),
        )
        .filter(
          (f) => f.orderType.equals('LD'),
        )
        .filter((f) => f.orderNumber.equals(orderNumber))
        .orderBy(
          (o) => o.lineNumber.asc(),
        )
        .watch()
        .listen(
      (draftTableRows) {
        rxSamplingOrderLines.assignAll(draftTableRows);
      },
    );

    _buyersLoading = Api.fetchBuyerInfos().then(
      (buyerInfos) => _rxBuyerInfos.addAll(buyerInfos),
    );

    _merchandisersLoading = Api.fetchMerchandiserNames(
            soldToNumber: _userController.rxUserDetail.value.soldToNumber)
        .then(
      (merchandiserNames) => rxMerchandisers.addAll(merchandiserNames),
    );

    rxMerchandiser.value = _userController.lastMerchandiser;

    rxMerchandiser.listen((merchandiser) {
      if (merchandiser.isNotEmpty) {
        _userController.lastMerchandiser = merchandiser;
      }
    });

    rxShade.listen(shadeListener);

    rxArticle.listen(
      (_) {
        _unlockUom();

        _selectIfOnlyOneOption(rxArticle.hashCode);

        _resetShade();
      },
    );

    rxBrand.listen((_) => _selectIfOnlyOneOption(rxBrand.hashCode));
    rxSubstrate.listen((_) => _selectIfOnlyOneOption(rxSubstrate.hashCode));
    rxTex.listen((_) => _selectIfOnlyOneOption(rxTex.hashCode));

    rxBuyerName.listen(_buyerNameListener);

    rxOtherBuyerName.listen(_otherBuyerListener);

    rxUomWithDesc.listen(_uomWithDescListener);

    rxUom.listen((_) {
      if (!_clearingForShade) {
        _selectIfOnlyOneOption(rxUom.hashCode);
      }
    });

    rxFileName.listen(_fileNameListener);

    rxL.listen(labListener);

    rxA.listen(labListener);
  }

  void labListener(String _) {
    if (rxL.isEmpty) {
      rxA.value = '';
    }

    if (rxA.isEmpty) {
      rxB.value = '';
    }
  }

  void _uomWithDescListener(String newUomWithDesc) {
    if (newUomWithDesc.isNotEmpty) {
      final article = rxArticle.value.trim();

      final uom = newUomWithDesc.split(' - ')[0].trim();

      final item = catalogController.orderItems.firstWhereOrNull(
        (row) => row.article.trim() == article && row.uom.trim() == uom,
      );

      debugPrint('[UOM TRACE] 7. UOM "$newUomWithDesc" for $article: '
          'catalog row ${item == null ? 'NOT FOUND (Ticket etc. not filled '
              'from the catalog)' : 'found: ticket "${item.ticket}", brand '
              '"${item.brandDesc}", tex "${item.tex}", substrate '
              '"${item.substrateDesc}"'}');
    }

    if (newUomWithDesc.isNotEmpty) {
      rxUom.value = newUomWithDesc.split(' - ')[0];
    } else {
      rxUom.value = '';
    }

    final shadeToKeep = _shadeToKeep;

    _shadeToKeep = null;

    // UOM cleared by the user: the Shade stays, so a UOM can be picked again.
    final keepOnUomCleared =
        newUomWithDesc.isEmpty && shadeToKeep == null ? rxShade.value : '';

    _resetShade(keepShade: shadeToKeep ?? keepOnUomCleared);

    if (shadeToKeep != null) {
      shadeListener(shadeToKeep);
    }
  }

  void _resetShade({String keepShade = ''}) {
    rxShade.value = keepShade;

    rxShades.clear();

    final article = rxArticle.value.trim();

    // A UOM derived from the shade must not narrow the shade list, or no
    // shade of another UOM could be picked.
    final uom = rxUomLocked.value ? '' : rxUom.value.trim();

    if (article.isNotEmpty) {
      _shadesLoading = _shadeUomsFor(article).then(
        (shadeUoms) {
          if (rxArticle.value.trim() != article) {
            return;
          }

          final validShades = shadeUoms.entries
              .where((entry) => uom.isEmpty || entry.value.contains(uom))
              .map((entry) => entry.key)
              .where(
                (shade) => !skipShades.contains(shade),
              )
              .toList()
            ..sort(
              (a, b) {
                if (a.startsWith('SWT') && b.startsWith('SWT')) {
                  final aNum = int.tryParse(a.substring(3)) ?? 0;
                  final bNum = int.tryParse(b.substring(3)) ?? 0;
                  return aNum.compareTo(bNum);
                } else if (a.startsWith('SWT')) {
                  return -1;
                } else if (b.startsWith('SWT')) {
                  return 1;
                } else {
                  return a.compareTo(b);
                }
              },
            );

          rxShades.assignAll(validShades);

          if (_openShadeWhenLoaded) {
            _openShadeWhenLoaded = false;

            focusShade();
          }
        },
      );
    }
  }

  void _fileNameListener(String newFileName) {
    if (newFileName.isEmpty) {
      rxFileBytes.value = null;
    }
  }

  /// Key of the Shade field, used to open it after an Article is picked.
  final shadeDropdownKey = GlobalKey<DropdownSearchState<String>>();

  void focusShade() {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => shadeDropdownKey.currentState?.openDropDownSearch(),
    );
  }

  /// Set when the user picks an Article; Shade opens once the article's
  /// shades are loaded.
  bool _openShadeWhenLoaded = false;

  /// The article's shades being loaded into [rxShades] (resetShade), or
  /// null.
  Future<void>? _shadesLoading;

  /// For the Shade field opened while its list is still loading: waits
  /// for it (the field shows its spinner) instead of showing "No record
  /// found". The field is open already, so it is not opened again.
  Future<void> waitForShades() async {
    _openShadeWhenLoaded = false;

    final loading = _shadesLoading;

    if (loading != null && rxShades.isEmpty) {
      debugPrint('[SHADES] Shade opened while ${rxArticle.value.trim()} '
          'shades load: waiting for them');

      try {
        await loading;
      } catch (e) {
        debugPrint('[SHADES] Shades did not load: $e');
      }
    }
  }

  /// Article picked by the user: the cursor moves on to Shade.
  void onArticlePicked(String article) {
    _openShadeWhenLoaded = article.trim().isNotEmpty && rxShade.value.isEmpty;
  }

  /// Set while [onShadePicked] clears the UOM, so the UOM listener does not
  /// clear the Article with it.
  bool _clearingForShade = false;

  /// Shade cleared by the user: the UOM derived from it and the Ticket that
  /// follows the UOM go blank too. Article stays.
  void onShadePicked(String shade) {
    if (shade.isNotEmpty) {
      return;
    }

    _unlockUom();

    _clearingForShade = true;

    try {
      rxUomWithDesc.value = '';

      rxUom.value = '';

      rxTicket.value = '';
    } finally {
      _clearingForShade = false;
    }
  }

  /// Shade typed before UOM; restored after the UOM change resets shades.
  String? _shadeToKeep;

  final _shadeUomLookup = ShadeUomLookup();

  Future<Map<String, List<String>>> _shadeUomsFor(String article) =>
      _shadeUomLookup.forArticle(article, catalogController.orderItems);

  /// True while the UOM (K2) was derived from Article (K1) + Shade (K3); the
  /// UOM field is read-only meanwhile.
  final rxUomLocked = false.obs;

  /// UOMs that carry the entered shade, when the user must choose one.
  final rxShadeUomChoices = <String>[].obs;

  /// Shade the locked UOM was derived for.
  String? _autoUomShade;

  /// Key of the UOM field, used to open it when the user must choose a UOM.
  final uomDropdownKey = GlobalKey<DropdownSearchState<String>>();

  void _unlockUom() {
    rxUomLocked.value = false;

    rxShadeUomChoices.clear();

    _autoUomShade = null;
  }

  /// Options for the UOM field: the shade's UOMs when several carry it,
  /// otherwise the article's catalog UOMs.
  List<String> get uomChoices => rxShadeUomChoices.isNotEmpty
      ? rxShadeUomChoices.toList()
      : uniqueFilteredUoms;

  /// Sets the UOM (K2) for the entered Article (K1) and Shade (K3): the
  /// article's UOMs in the item catalog (ORCH55_GetItemCatalogInfo) that carry
  /// the shade in the JDE item master (F4101 SEG1/SEG2/SEG3, SRP1 IND/SPE).
  /// One UOM: filled and locked. Several: offered as the only choices.
  /// None: "UOM not found", field stays editable.
  /// Typed shades: taken when JDE has them under any article, mapped to the
  /// article or not; random text is refused.
  late final _shadeCheck = ShadeJdeCheck(skipShades: skipShades);

  /// For the Shade dropdown: typed text is offered only when JDE has it, so
  /// random text shows "No record found".
  Future<bool> isTypedShadeInJde(String shade) =>
      _shadeCheck.offersTyped(shade);

  /// The Shade may go on a line: one of the article's shades, or a JDE
  /// shade. Random text is refused with a message.
  Future<bool> _checkShadeForLine() => _shadeCheck.allowsForLine(
        shade: rxShade.value,
        article: rxArticle.value.trim(),
        articleShades: rxShades,
      );

  /// A typed shade that is not one of the article's shades and has no UOM
  /// for the article in JDE: kept when JDE has it under another article,
  /// with the UOM picked from the article's UOMs (true); random text is
  /// cleared with a message (true). False when the shade is gone or changed
  /// meanwhile.
  Future<bool> _keepTypedJdeShade(String shade) async {
    final article = rxArticle.value.trim();

    final exists = await _shadeCheck.isJdeShade(shade);

    if (rxShade.value != shade || rxArticle.value.trim() != article) {
      return true;
    }

    if (exists == true) {
      debugPrint('[UOM TRACE] 6. $shade is in JDE but not mapped to '
          '$article: kept, the user picks the UOM');

      // Keep the shade when the chosen UOM resets the shade list.
      _shadeToKeep = shade;

      WidgetsBinding.instance.addPostFrameCallback(
        (_) => uomDropdownKey.currentState?.openDropDownSearch(),
      );

      return true;
    }

    debugPrint('[SHADES] $shade is not in JDE: cleared');

    rxShade.value = '';

    ShadeJdeCheck.showNotFound(shade, couldNotCheck: exists == null);

    return true;
  }

  Future<void> _autoSelectUom(String shade) async {
    final article = rxArticle.value.trim();

    // The UOMs the shade list was loaded with (the article's catalog UOMs).
    final shadeUoms = await _shadeUomsFor(article);

    var uoms = shadeUoms[shade] ?? <String>[];

    if (uoms.isEmpty) {
      // Shade typed, or its UOMs unknown (Article-only fallback): ask JDE
      // for this shade directly, kept to the article's catalog UOMs.
      uoms = (await Api.fetchUomsForShade(article: article, shade: shade))
          .where(uniqueFilteredUoms.contains)
          .toList();

      debugPrint('[UOM TRACE] 5. $shade not in the shade list UOMs of '
          '$article: JDE Article + Shade gave [${uoms.join(', ')}]');
    }

    debugPrint('[UOM TRACE] 6. $article / $shade: UOMs to use '
        '[${uoms.join(', ')}]');

    if (rxShade.value != shade ||
        rxArticle.value.trim() != article ||
        (rxUom.value.trim().isNotEmpty && !rxUomLocked.value)) {
      debugPrint('[UOM TRACE] 6. UOM not set: shade or article changed '
          'meanwhile, or UOM "${rxUom.value.trim()}" was chosen by hand');

      return;
    }

    if (uoms.length == 1) {
      final uom = uoms.first;

      debugPrint('[UOM TRACE] 6. One UOM: $uom filled and locked');

      rxShadeUomChoices.clear();

      rxUomLocked.value = true;

      _autoUomShade = shade;

      if (rxUom.value.trim() != uom) {
        _shadeToKeep = shade;

        rxUomWithDesc.value =
            '$uom - ${orderReviewController.getUomDescription(uom)}';
      }

      return;
    }

    rxUomLocked.value = false;

    _autoUomShade = null;

    if (uoms.isEmpty) {
      debugPrint('[UOM TRACE] 6. No UOM for $article / $shade: '
          '"UOM not found"');

      rxShadeUomChoices.clear();

      if (!rxShades.contains(shade) && await _keepTypedJdeShade(shade)) {
        return;
      }

      toastification.show(
        autoCloseDuration: Duration(seconds: 4),
        primaryColor: VardhmanColors.red,
        title: Text('UOM not found for article $article and shade $shade'),
      );

      return;
    }

    // Keep the shade when the chosen UOM resets the shade list.
    _shadeToKeep = shade;

    debugPrint('[UOM TRACE] 6. Several UOMs [${uoms.join(', ')}]: the user '
        'chooses one');

    rxShadeUomChoices.assignAll(uoms);

    toastification.show(
      autoCloseDuration: Duration(seconds: 4),
      primaryColor: VardhmanColors.orange,
      title: Text(
        'Shade $shade exists in UOMs ${uoms.join(', ')}. Please choose the UOM',
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback(
      (_) => uomDropdownKey.currentState?.openDropDownSearch(),
    );
  }

  void shadeListener(String newShade) {
    rxColor.value = '';

    // L / A / B are for SWT (swatch) shades only: cleared for any other
    // shade, so a disabled field never keeps a value. Clearing L clears A
    // and B (labListener).
    if (!newShade.startsWith('SWT')) {
      rxL.value = '';
    }

    if (_shadeToKeep != null && newShade != _shadeToKeep) {
      _shadeToKeep = null;
    }

    if (newShade != _autoUomShade) {
      rxShadeUomChoices.clear();
    }

    if (newShade.isEmpty) {
      _unlockUom();
    } else if (rxUom.value.trim().isEmpty ||
        (rxUomLocked.value && newShade != _autoUomShade)) {
      _autoSelectUom(newShade);
    }
  }

  void _buyerNameListener(String newBuyerName) {
    final buyerName = newBuyerName.trim();

    rxBuyerInfo.value = null;
    rxOtherBuyerName.value = '';
    _rxBuyerCode.value = '';
    rxFirstLightSource.value = '';
    rxSecondLightSource.value = '';

    if (buyerName.isNotEmpty && buyerName != 'OTHER') {
      final buyerInfo = _rxBuyerInfos.firstWhereOrNull(
        (buyerInfo) => buyerInfo.name == buyerName,
      );

      if (buyerInfo != null) {
        rxBuyerInfo.value = buyerInfo;
        _rxBuyerCode.value = buyerInfo.code;
        rxFirstLightSource.value = buyerInfo.firstLightSource;
        rxSecondLightSource.value = buyerInfo.secondLightSource;
      }
    }
  }

  void _otherBuyerListener(String newOtherBuyerName) {
    final otherBuyerName = newOtherBuyerName.trim();

    rxBuyerInfo.value = null;
    _rxBuyerCode.value = '';
    rxFirstLightSource.value = '';
    rxSecondLightSource.value = '';

    if (otherBuyerName.isNotEmpty && buyerNames.contains(otherBuyerName)) {
      final buyerInfo = _rxBuyerInfos.firstWhereOrNull(
        (buyerInfo) => buyerInfo.name == otherBuyerName,
      );

      if (buyerInfo != null) {
        rxBuyerInfo.value = buyerInfo;
        _rxBuyerCode.value = buyerInfo.code;
        rxFirstLightSource.value = buyerInfo.firstLightSource;
        rxSecondLightSource.value = buyerInfo.secondLightSource;
      }
    }
  }

  bool get isLightSource1Enabled {
    if (rxBuyerInfo.value != null) {
      return rxBuyerInfo.value!.firstLightSource.trim().isEmpty;
    } else {
      return rxOtherBuyerName.value.trim().isNotEmpty;
    }
  }

  bool get isLightSource2Enabled {
    if (rxBuyerInfo.value != null) {
      return rxBuyerInfo.value!.secondLightSource.trim().isEmpty;
    } else {
      return rxOtherBuyerName.value.trim().isNotEmpty;
    }
  }

  bool get isSwatchShade =>
      rxShade.value.isNotEmpty && rxShade.value.startsWith('SWT');

  /// L is entered only for a SWT shade; A after L, B after A.
  bool get isLEnabled => isSwatchShade;

  bool get isAEnabled => isSwatchShade && rxL.isNotEmpty;

  bool get isBEnabled => isSwatchShade && rxA.isNotEmpty;

  bool get isOtherBuyer => rxBuyerName.value == 'OTHER';

  List<String> get buyerNames =>
      ['OTHER', ..._rxBuyerInfos.map((buyerInfo) => buyerInfo.name)];

  List<String> get firstLightSources =>
      rxBuyerInfo.value?.firstLightSource.trim().isEmpty ?? true
          ? _otherLightSouces
              .where((lightSource) => lightSource != rxSecondLightSource.value)
              .toList()
          : [rxFirstLightSource.value];

  List<String> get secondLightSources =>
      rxBuyerInfo.value?.secondLightSource.trim().isEmpty ?? true
          ? _otherLightSouces
              .where((lightSource) => lightSource != rxFirstLightSource.value)
              .toList()
          : [rxSecondLightSource.value];

  void _selectIfOnlyOneOption(int hashCode) {
    if (hashCode == rxArticle.hashCode && rxArticle.value.isEmpty) {
      rxUom.value = '';
      rxUomWithDesc.value = '';
      rxBrand.value = '';
      rxSubstrate.value = '';
      rxTex.value = '';
      rxTicket.value = '';
    } else if (hashCode == rxUom.hashCode && rxUom.value.isEmpty) {
      // UOM cleared: Article and the fields filled from it stay; only the
      // Ticket, which follows the UOM, goes blank.
      rxTicket.value = '';
    } else if (hashCode == rxBrand.hashCode && rxBrand.value.isEmpty) {
      rxArticle.value = '';
      rxUom.value = '';
      rxUomWithDesc.value = '';
      rxSubstrate.value = '';
      rxTex.value = '';
      rxTicket.value = '';
    } else if (hashCode == rxSubstrate.hashCode && rxSubstrate.value.isEmpty) {
      rxArticle.value = '';
      rxUom.value = '';
      rxUomWithDesc.value = '';
      rxBrand.value = '';
      rxTex.value = '';
      rxTicket.value = '';
    } else if (hashCode == rxTex.hashCode && rxTex.value.isEmpty) {
      rxArticle.value = '';
      rxUom.value = '';
      rxUomWithDesc.value = '';
      rxBrand.value = '';
      rxSubstrate.value = '';
      rxTicket.value = '';
    } else {
      if (hashCode != rxArticle.hashCode &&
          uniqueFilteredArticles.length == 1) {
        rxArticle.value = uniqueFilteredArticles.first;
      }

      // UOM is not filled here: it follows from the shade (Sno 14).

      if (hashCode != rxBrand.hashCode && uniqueFilteredBrands.length == 1) {
        rxBrand.value = uniqueFilteredBrands.first;
      }

      if (hashCode != rxSubstrate.hashCode &&
          uniqueFilteredSubstrates.length == 1) {
        rxSubstrate.value = uniqueFilteredSubstrates.first;
      }

      if (hashCode != rxTex.hashCode && uniqueFilteredTexs.length == 1) {
        rxTex.value = uniqueFilteredTexs.first;
      }

      if (uniqueFilteredTickets.length == 1) {
        rxTicket.value = uniqueFilteredTickets.first;
      } else {
        rxTicket.value = '';
      }
    }
  }

  bool get canAddOrderLine =>
      rxShade.isNotEmpty &&
      (!isSwatchShade || rxColor.isNotEmpty) &&
      buyerOrOtherName.isNotEmpty &&
      rxMerchandiser.isNotEmpty &&
      rxFirstLightSource.value.isNotEmpty &&
      rxArticle.value.isNotEmpty;

  String get _colorRemark => [
        if (rxFileName.value.trim().isNotEmpty) 'QTX/XML',
        if (rxSecondLightSource.value.trim().isNotEmpty)
          rxSecondLightSource.value,
        if (rxColor.value.trim().isNotEmpty) rxColor.value,
        if (rxRemark.value.trim().isNotEmpty) rxRemark.value,
        if (rxL.value.trim().isNotEmpty) rxL.value,
        if (rxA.value.trim().isNotEmpty) rxA.value,
        if (rxB.value.trim().isNotEmpty) rxB.value,
        if (rxRequestType.value.isNotEmpty) rxRequestType.value,
        if (rxEndUse.value.isNotEmpty) rxEndUse.value,
      ].join('|');

  int get _lastLineNumber => rxSamplingOrderLines.lastOrNull?.lineNumber ?? 0;

  bool validateInputs() {
    inputsInError.clear();

    if (rxUom.value.trim().isEmpty) {
      inputsInError.add(rxUom);
    }

    if (rxMerchandiser.value.trim().isEmpty) {
      inputsInError.add(rxMerchandiser);
    }

    if (rxBuyerName.value.trim().isEmpty) {
      inputsInError.add(rxBuyerName);
    }

    if (isOtherBuyer && rxOtherBuyerName.value.trim().isEmpty) {
      inputsInError.add(rxOtherBuyerName);
    }

    if (rxFirstLightSource.value.trim().isEmpty) {
      inputsInError.add(rxFirstLightSource);
    }

    if (rxArticle.value.trim().isEmpty) {
      inputsInError.add(rxArticle);
    }

    if (rxShade.value.trim().isEmpty) {
      inputsInError.add(rxShade);
    }

    if (isSwatchShade && rxColor.value.trim().isEmpty) {
      inputsInError.add(rxColor);
    }

    if (rxL.isNotEmpty) {
      if (rxA.isEmpty) {
        inputsInError.add(rxA);
      } else if (rxB.isEmpty) {
        inputsInError.add(rxB);
      }
    }

    return inputsInError.isEmpty;
  }

  Future<void> addLapdipOrderLine() async {
    if (!validateInputs()) {
      // toastification.show(
      //   autoCloseDuration: Duration(seconds: 3),
      //   primaryColor: VardhmanColors.red,
      //   title: Text('Please fill all the required fields'),
      // );
    } else if (!await _checkShadeForLine()) {
      // Neither the article's shade nor a JDE shade: message shown.
    } else if (rxSamplingOrderLines.any(
      (samplingOrderLine) =>
          samplingOrderLine.article == rxArticle.value &&
          samplingOrderLine.shade == rxShade.value,
    )) {
      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: Text('Duplicate Article and Shade combination'),
      );
    } else {
      _database.managers.draftTable.create(
        (o) => o(
          article: rxArticle.value,
          billingType: rxBillingType.value,
          brand: rxBrand.value,
          buyer: buyerOrOtherName,
          buyerCode: _rxBuyerCode.value,
          colorName: rxColor.value,
          remark: rxRemark.value,
          endUse: rxEndUse.value,
          firstLightSource: rxFirstLightSource.value,
          lab: '${rxL.value},${rxA.value},${rxB.value}',
          lineNumber: _lastLineNumber + 1,
          orderNumber: orderNumber,
          orderType: 'LD',
          quantity: 1,
          requestType: rxRequestType.value,
          secondLightSource: rxSecondLightSource.value,
          shade: rxShade.value,
          soldTo: _userController.rxUserDetail.value.soldToNumber,
          substrate: rxSubstrate.value,
          tex: rxTex.value,
          ticket: rxTicket.value,
          uom: rxUom.value,
          colorRemark: _colorRemark,
          lastUpdated: DateTime.now(),
          merchandiser: rxMerchandiser.value,
          qtxFileName: rxFileName.value,
          qtxFileBytes: drift.Value(rxFileBytes.value),
          poNumber: '',
          poFileName: '',
        ),
        mode: drift.InsertMode.insertOrReplace,
      );

      _clearForNextLine();
    }
  }

  String get buyerOrOtherName =>
      isOtherBuyer ? rxOtherBuyerName.value : rxBuyerName.value;

  Future<void> updateLapdipOrderLine() async {
    final selectedSamplingOrderLine = rxSelectedSamplingOrderLines.first;

    if (!validateInputs()) {
      // toastification.show(
      //   autoCloseDuration: Duration(seconds: 3),
      //   primaryColor: VardhmanColors.red,
      //   title: Text('Please fill all the required fields'),
      // );
    } else if (!await _checkShadeForLine()) {
      // Neither the article's shade nor a JDE shade: message shown.
    } else if (rxSamplingOrderLines.any(
      (samplingOrderLine) =>
          samplingOrderLine != selectedSamplingOrderLine &&
          samplingOrderLine.article == rxArticle.value &&
          samplingOrderLine.shade == rxShade.value,
    )) {
      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: Text('Duplicate Article and Shade combination'),
      );
    } else {
      _database.managers.draftTable
          .filter((f) => f.orderNumber.equals(orderNumber))
          .filter(
              (f) => f.lineNumber.equals(selectedSamplingOrderLine.lineNumber))
          .update(
            (o) => o(
              article: drift.Value(rxArticle.value),
              billingType: drift.Value(rxBillingType.value),
              brand: drift.Value(rxBrand.value),
              buyer: drift.Value(buyerOrOtherName),
              buyerCode: drift.Value(_rxBuyerCode.value),
              colorName: drift.Value(rxColor.value),
              remark: drift.Value(rxRemark.value),
              endUse: drift.Value(rxEndUse.value),
              firstLightSource: drift.Value(rxFirstLightSource.value),
              lab: drift.Value('${rxL.value},${rxA.value},${rxB.value}'),
              lineNumber: drift.Value(selectedSamplingOrderLine.lineNumber),
              orderNumber: drift.Value(selectedSamplingOrderLine.orderNumber),
              orderType: drift.Value(selectedSamplingOrderLine.orderType),
              quantity: drift.Value(selectedSamplingOrderLine.quantity),
              requestType: drift.Value(rxRequestType.value),
              secondLightSource: drift.Value(rxSecondLightSource.value),
              shade: drift.Value(rxShade.value),
              soldTo:
                  drift.Value(_userController.rxUserDetail.value.soldToNumber),
              substrate: drift.Value(rxSubstrate.value),
              tex: drift.Value(rxTex.value),
              ticket: drift.Value(rxTicket.value),
              uom: drift.Value(rxUom.value),
              colorRemark: drift.Value(_colorRemark),
              lastUpdated: drift.Value(DateTime.now()),
              merchandiser: drift.Value(rxMerchandiser.value),
              qtxFileName: drift.Value(rxFileName.value),
              qtxFileBytes: drift.Value(rxFileBytes.value),
            ),
          );

      // Back to adding.
      rxSelectedSamplingOrderLines.clear();

      _clearForNextLine();
    }
  }

  /// After a line is added or updated the user picks a shade again for the
  /// same article: Shade, UOM, Ticket, Color Name and L / A / B go blank and
  /// the shade list is reloaded for the article. The Article and what it
  /// maps to (Brand, Tex, Substrate) stay, as do the order-level fields.
  void _clearForNextLine() {
    // The shade listener clears Color and L / A / B (not an SWT shade).
    rxShade.value = '';

    // As when the user clears the shade: UOM and Ticket go blank without
    // the UOM listener clearing the Article; the shade list is reloaded.
    onShadePicked('');

    rxColor.value = '';

    rxL.value = '';

    debugPrint('[ORDERS] Sampling line saved: Shade, UOM, Ticket, Color and '
        'L/A/B cleared for the next line of ${rxArticle.value}');
  }

  void deleteSelectedLines() {
    for (DraftTableData samplingOrderLine in rxSelectedSamplingOrderLines) {
      _database.managers.draftTable
          .filter((f) => f.orderNumber.equals(orderNumber))
          .filter((f) => f.lineNumber.equals(samplingOrderLine.lineNumber))
          .delete();
    }

    rxSelectedSamplingOrderLines.clear();
  }

  bool get canClearInputs =>
      rxColor.value != '' ||
      rxEndUse.value != '' ||
      rxRequestType.value != '' ||
      rxL.value != '' ||
      rxA.value != '' ||
      rxB.value != '' ||
      rxRemark.value != '' ||
      rxSubstrate.value != '' ||
      rxTicket.value != '' ||
      rxTex.value != '' ||
      rxBrand.value != '' ||
      rxArticle.value != '' ||
      rxShade.value != '' ||
      rxMerchandiser.value != '' ||
      rxBuyerName.value != '' ||
      rxOtherBuyerName.value != '' ||
      _rxBuyerCode.value != '' ||
      rxFirstLightSource.value != '' ||
      rxSecondLightSource.value != '' ||
      rxFileName.value != '' ||
      rxFileBytes.value != null ||
      rxUomWithDesc.value != '' ||
      rxUom.value != '';

  void clearAllInputs({List<int> skipHashCodes = const []}) {
    if (!skipHashCodes.contains(rxColor.hashCode)) {
      rxColor.value = '';
    }
    if (!skipHashCodes.contains(rxEndUse.hashCode)) {
      rxEndUse.value = '';
    }
    if (!skipHashCodes.contains(rxRequestType.hashCode)) {
      rxRequestType.value = '';
    }
    if (!skipHashCodes.contains(rxL.hashCode)) {
      rxL.value = '';
    }
    if (!skipHashCodes.contains(rxA.hashCode)) {
      rxA.value = '';
    }
    if (!skipHashCodes.contains(rxB.hashCode)) {
      rxB.value = '';
    }
    if (!skipHashCodes.contains(rxRemark.hashCode)) {
      rxRemark.value = '';
    }
    if (!skipHashCodes.contains(rxSubstrate.hashCode)) {
      rxSubstrate.value = '';
    }
    if (!skipHashCodes.contains(rxTicket.hashCode)) {
      rxTicket.value = '';
    }
    if (!skipHashCodes.contains(rxTex.hashCode)) {
      rxTex.value = '';
    }
    if (!skipHashCodes.contains(rxBrand.hashCode)) {
      rxBrand.value = '';
    }
    if (!skipHashCodes.contains(rxArticle.hashCode)) {
      rxArticle.value = '';
    }
    if (!skipHashCodes.contains(rxShade.hashCode)) {
      rxShade.value = '';
    }
    if (!skipHashCodes.contains(rxMerchandiser.hashCode)) {
      rxMerchandiser.value = '';
    }
    if (!skipHashCodes.contains(rxBuyerName.hashCode)) {
      rxBuyerName.value = '';
    }
    if (!skipHashCodes.contains(rxOtherBuyerName.hashCode)) {
      rxOtherBuyerName.value = '';
    }
    if (!skipHashCodes.contains(_rxBuyerCode.hashCode)) {
      _rxBuyerCode.value = '';
    }
    if (!skipHashCodes.contains(rxFirstLightSource.hashCode)) {
      rxFirstLightSource.value = '';
    }
    if (!skipHashCodes.contains(rxSecondLightSource.hashCode)) {
      rxSecondLightSource.value = '';
    }
    if (!skipHashCodes.contains(rxFileName.hashCode)) {
      rxFileName.value = '';
    }
    if (!skipHashCodes.contains(rxUomWithDesc.hashCode)) {
      rxUomWithDesc.value = '';
    }
  }

  List<String> get uniqueFilteredArticles => catalogController.orderItems
      .where(
        (itemCatalogInfo) =>
            (rxUom.value.isNotEmpty
                ? itemCatalogInfo.uom == (rxUom.value)
                : true) &&
            (rxBrand.value.isNotEmpty
                ? itemCatalogInfo.brandDesc == (rxBrand.value)
                : true) &&
            (rxSubstrate.value.isNotEmpty
                ? itemCatalogInfo.substrateDesc == (rxSubstrate.value)
                : true) &&
            (rxTex.value.isNotEmpty
                ? itemCatalogInfo.tex == (rxTex.value)
                : true),
      )
      .map((e) => e.article)
      .toSet()
      .toList();

  List<String> get uniqueFilteredUoms => catalogController.orderItems
      .where(
        (itemCatalogInfo) =>
            (rxArticle.value.isNotEmpty
                ? itemCatalogInfo.article == (rxArticle.value)
                : true) &&
            (rxBrand.value.isNotEmpty
                ? itemCatalogInfo.brandDesc == (rxBrand.value)
                : true) &&
            (rxSubstrate.value.isNotEmpty
                ? itemCatalogInfo.substrateDesc == (rxSubstrate.value)
                : true) &&
            (rxTex.value.isNotEmpty
                ? itemCatalogInfo.tex == (rxTex.value)
                : true),
      )
      .map((e) => e.uom)
      .toSet()
      .toList();

  List<String> get uniqueFilteredBrands => catalogController.orderItems
      .where(
        (itemCatalogInfo) =>
            (rxArticle.value.isNotEmpty
                ? itemCatalogInfo.article == (rxArticle.value)
                : true) &&
            (rxUom.value.isNotEmpty
                ? itemCatalogInfo.uom == (rxUom.value)
                : true) &&
            (rxSubstrate.value.isNotEmpty
                ? itemCatalogInfo.substrateDesc == (rxSubstrate.value)
                : true) &&
            (rxTex.value.isNotEmpty
                ? itemCatalogInfo.tex == (rxTex.value)
                : true),
      )
      .map((e) => e.brandDesc)
      .toSet()
      .toList();

  List<String> get uniqueFilteredSubstrates => catalogController.orderItems
      .where(
        (itemCatalogInfo) =>
            (rxArticle.value.isNotEmpty
                ? itemCatalogInfo.article == (rxArticle.value)
                : true) &&
            (rxUom.value.isNotEmpty
                ? itemCatalogInfo.uom == (rxUom.value)
                : true) &&
            (rxBrand.value.isNotEmpty
                ? itemCatalogInfo.brandDesc == (rxBrand.value)
                : true) &&
            (rxTex.value.isNotEmpty
                ? itemCatalogInfo.tex == (rxTex.value)
                : true),
      )
      .map((e) => e.substrateDesc)
      .toSet()
      .toList();

  List<String> get uniqueFilteredTexs => catalogController.orderItems
      .where(
        (itemCatalogInfo) =>
            (rxArticle.value.isNotEmpty
                ? itemCatalogInfo.article == (rxArticle.value)
                : true) &&
            (rxUom.value.isNotEmpty
                ? itemCatalogInfo.uom == (rxUom.value)
                : true) &&
            (rxBrand.value.isNotEmpty
                ? itemCatalogInfo.brandDesc == (rxBrand.value)
                : true) &&
            (rxSubstrate.value.isNotEmpty
                ? itemCatalogInfo.substrateDesc == (rxSubstrate.value)
                : true),
      )
      .map((e) => e.tex)
      .toSet()
      .toList();

  List<String> get uniqueFilteredTickets => catalogController.orderItems
      .where(
        (itemCatalogInfo) =>
            (rxArticle.value.isNotEmpty
                ? itemCatalogInfo.article == (rxArticle.value)
                : true) &&
            (rxUom.value.isNotEmpty
                ? itemCatalogInfo.uom == (rxUom.value)
                : true) &&
            (rxBrand.value.isNotEmpty
                ? itemCatalogInfo.brandDesc == (rxBrand.value)
                : true) &&
            (rxSubstrate.value.isNotEmpty
                ? itemCatalogInfo.substrateDesc == (rxSubstrate.value)
                : true) &&
            (rxTex.value.isNotEmpty
                ? itemCatalogInfo.tex == (rxTex.value)
                : true),
      )
      .map((e) => e.ticket)
      .toSet()
      .toList();

  bool _isSubmitting = false;

  /// Order number allocated by the first submit attempt. Reused on retry so a
  /// failed or timed-out submit does not burn a number or create a second
  /// JDE order under a different batch number.
  int? _submitOrderNumber;

  Future<void> submitOrder() async {
    if (_isSubmitting) {
      return;
    }

    _isSubmitting = true;

    try {
      await _submitOrder();
    } finally {
      _isSubmitting = false;
    }
  }

  Future<void> _submitOrder() async {
    String? fileType;
    final submitSamplingOrderNumber =
        _submitOrderNumber ??= await Api.fetchSamplingOrderNumber();

    if (submitSamplingOrderNumber == null) {
      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: Text('Could not get an order number from JDE. Please retry.'),
      );

      return;
    }

    for (var samplingOrderLine in rxSamplingOrderLines) {
      if (samplingOrderLine.qtxFileName.isNotEmpty &&
          samplingOrderLine.qtxFileBytes != null) {
        final lineNumber = 1001;
        // final lineNumber = (rxDtmOrderLines.indexOf(dtmOrderLine) + 1) + 1000;

        await Api.uploadMediaAttachment(
          fileBytes: samplingOrderLine.qtxFileBytes!,
          fileName: samplingOrderLine.qtxFileName,
          moKey:
              'QTX|QT|||$submitSamplingOrderNumber|${_userController.rxUserDetail.value.soldToNumber}|$lineNumber|',
          moStructure: 'GT00092',
          version: 'VYTL0016',
          formName: 'P00092_W00092D',
        );

        fileType = samplingOrderLine.qtxFileName.split('.').lastOrNull;
      }
    }

    if (fileType != null) {
      String emails = await Api.fetchSamplingEmailAddresses();

      await Api.supplementalDataEntry(
        databaseCode: 'QTX',
        dataType: 'QT',
        orderNumber: submitSamplingOrderNumber,
        lineNumber: 1001,
        b2bOrderNumber: 'B2BS$submitSamplingOrderNumber',
        soldToNumber: _userController.rxUserDetail.value.soldToNumber,
        userName: _userController.rxUserDetail.value.name,
      );

      await Api.supplementalDataWrapper(
        databaseCode: 'QTX',
        dataType: 'QT',
        fileType: 'QTX/XML File',
        orderNumber: submitSamplingOrderNumber,
        lineNumber: 1001,
        soldTo: _userController.rxUserDetail.value.soldToNumber,
        emailAddresses: emails,
      );
    }

    final isSubmitted = await orderReviewController.submitSamplingOrder(
      b2bOrderNumber: 'B2BS$submitSamplingOrderNumber',
      merchandiserName: rxMerchandiser.value,
      samplingOrderLines: rxSamplingOrderLines,
    );

    if (isSubmitted) {
      _submitOrderNumber = null;

      _database.managers.draftTable
          .filter((f) => f.orderNumber.equals(orderNumber))
          .delete();

      Get.back();
    }
  }

  bool get canSubmit =>
      rxMerchandiser.value.isNotEmpty && rxSamplingOrderLines.isNotEmpty;

  void selectSamplingOrderLine(DraftTableData samplingOrderLine) {
    if (rxSelectedSamplingOrderLines.contains(samplingOrderLine)) {
      rxSelectedSamplingOrderLines.remove(samplingOrderLine);
    } else {
      rxSelectedSamplingOrderLines.add(samplingOrderLine);
    }

    if (rxSelectedSamplingOrderLines.isNotEmpty) {
      clearAllInputs();

      _populateInputs(samplingOrderLine: rxSelectedSamplingOrderLines.last);
    }
  }

  void _populateInputs({required DraftTableData samplingOrderLine}) {
    final labParts = samplingOrderLine.lab.split(',');
    final isOtherBuyer = !buyerNames.contains(samplingOrderLine.buyer);
    rxMerchandiser.value = samplingOrderLine.merchandiser;
    rxBuyerName.value = isOtherBuyer ? 'OTHER' : samplingOrderLine.buyer;
    rxOtherBuyerName.value = isOtherBuyer ? samplingOrderLine.buyer : '';
    _rxBuyerCode.value = samplingOrderLine.buyerCode;
    rxFirstLightSource.value = samplingOrderLine.firstLightSource;
    rxSecondLightSource.value = samplingOrderLine.secondLightSource;
    rxArticle.value = samplingOrderLine.article;
    rxUomWithDesc.value =
        '${samplingOrderLine.uom} - ${orderReviewController.getUomDescription(samplingOrderLine.uom)}';
    rxShade.value = samplingOrderLine.shade;
    rxColor.value = samplingOrderLine.colorName;
    rxL.value = labParts[0];
    rxA.value = labParts[1];
    rxB.value = labParts[2];
    rxRequestType.value = samplingOrderLine.requestType;
    rxEndUse.value = samplingOrderLine.endUse;
    rxFileName.value = samplingOrderLine.qtxFileName;
    rxFileBytes.value = samplingOrderLine.qtxFileBytes;
    rxRemark.value = samplingOrderLine.remark;
  }

  bool get merchandiserHasError => inputsInError.contains(rxMerchandiser);

  bool get buyerNameHasError => inputsInError.contains(rxBuyerName);

  bool get otherBuyerNameHasError => inputsInError.contains(rxOtherBuyerName);

  bool get firstLightSourceHasError =>
      inputsInError.contains(rxFirstLightSource);

  bool get articleHasError => inputsInError.contains(rxArticle);

  bool get shadeHasError => inputsInError.contains(rxShade);

  bool get colorHasError => inputsInError.contains(rxColor);

  bool get uomHasError => inputsInError.contains(rxUom);

  bool get rxAHasError => inputsInError.contains(rxA);

  bool get rxBHasError => inputsInError.contains(rxB);

  List<DraftTableData> get samplingOrderLinesDescending =>
      rxSamplingOrderLines.toList()
        ..sort(
          (a, b) => b.lineNumber.compareTo(a.lineNumber),
        );
}
