import 'package:flutter/foundation.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/item_catalog_info.dart';

/// Shade -> UOMs of one article (Sno 14), loaded once per article. Feeds the
/// Shade list right after the Article (K1) is picked, and the UOM (K2) once
/// the Shade (K3) is picked, on the order entry screens.
class ShadeUomLookup {
  ShadeUomLookup({this.shadeStartsWith = ''});

  /// Limits the shades, e.g. 'SWT' for DTM swatches.
  final String shadeStartsWith;

  Future<Map<String, List<String>>>? _shadeUoms;

  String? _article;

  /// [catalogItems]: the item catalog (ORCH55_GetItemCatalogInfo), giving
  /// the article's UOMs.
  Future<Map<String, List<String>>> forArticle(
    String article,
    List<ItemCatalogInfo> catalogItems,
  ) {
    if (article == _article && _shadeUoms != null) {
      debugPrint('[UOM TRACE] 3. forArticle($article): cached shade list '
          'reused, no new F4101 calls');

      return _shadeUoms!;
    }

    final articleRows =
        catalogItems.where((item) => item.article.trim() == article).toList();

    debugPrint('[UOM TRACE] 3. forArticle($article): ${catalogItems.length} '
        'catalog items passed in (catalogController.orderItems, from '
        'ORCH55_GetItemCatalogInfo), ${articleRows.length} rows of $article:');

    for (final item in articleRows) {
      debugPrint('[UOM TRACE] 3.   $article row: UOM "${item.uom}", category '
          '${item.category}, ticket "${item.ticket}", brand "${item.brandDesc}"'
          ', tex "${item.tex}", substrate "${item.substrateDesc}"');
    }

    // Trimmed: JDE pads these fields.
    final uoms = articleRows
        .map((item) => item.uom.trim())
        .where((uom) => uom.isNotEmpty)
        .toSet()
        .toList();

    debugPrint('[UOM TRACE] 3. forArticle($article): UOMs for the shade '
        'queries [${uoms.join(', ')}] -> one F4101 call per UOM'
        '${shadeStartsWith.isEmpty ? '' : ', shades starting $shadeStartsWith'}');

    _article = article;

    return _shadeUoms = Api.fetchShadeUoms(
      article: article,
      uoms: uoms,
      shadeStartsWith: shadeStartsWith,
    ).then(
      (shadeUoms) {
        // Nothing found (catalog not loaded yet, or JDE failed): try again
        // next time instead of keeping the empty result.
        if (shadeUoms.isEmpty && _article == article) {
          _shadeUoms = null;
        }

        return shadeUoms;
      },
    );
  }
}
