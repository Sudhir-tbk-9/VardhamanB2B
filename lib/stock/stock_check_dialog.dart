import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/upper_case_text_formatter.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';

/// MTS branch plant checked by ORCH_55_BRANCH_STOCK_CHECK.
const mtsBranchPlant = '1090152';

/// Checks stock of one item at the MTS plant. The user enters the Article
/// and Shade; the UOM comes from JDE for that pair as on the order forms
/// (set and locked when there is one, a choice when there are several). The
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
  final _article = TextEditingController();
  final _shade = TextEditingController();
  final _quantity = TextEditingController();

  final _formKey = GlobalKey<FormState>();

  /// UOMs JDE has for the Article / Shade typed; null until looked up.
  List<String>? _uoms;
  String? _uom;
  bool _loadingUoms = false;

  /// Article / Shade [_uoms] were loaded for.
  String _uomsKey = '';

  Timer? _uomDebounce;

  _Outcome _outcome = _Outcome.none;
  num _requested = 0;
  String _checkedItem = '';

  @override
  void initState() {
    super.initState();

    _article.addListener(_onArticleOrShadeChanged);
    _shade.addListener(_onArticleOrShadeChanged);
    _quantity.addListener(_clearOutcome);
  }

  @override
  void dispose() {
    _uomDebounce?.cancel();
    _article.dispose();
    _shade.dispose();
    _quantity.dispose();
    super.dispose();
  }

  String get _key => '${_article.text.trim()}|${_shade.text.trim()}';

  void _clearOutcome() {
    if (_outcome != _Outcome.none) setState(() => _outcome = _Outcome.none);
  }

  void _onArticleOrShadeChanged() {
    _clearOutcome();

    if (_key == _uomsKey) return;

    _uomDebounce?.cancel();

    setState(() {
      _uoms = null;
      _uom = null;
      _uomsKey = '';
    });

    if (_article.text.trim().isEmpty || _shade.text.trim().isEmpty) return;

    _uomDebounce = Timer(const Duration(milliseconds: 600), _loadUoms);
  }

  Future<void> _loadUoms() async {
    final key = _key;
    if (key == _uomsKey ||
        _article.text.trim().isEmpty ||
        _shade.text.trim().isEmpty) {
      return;
    }

    _uomDebounce?.cancel();

    setState(() => _loadingUoms = true);

    final uoms = await Api.fetchUomsForShade(
      article: _article.text.trim(),
      shade: _shade.text.trim(),
    );

    // Article or Shade changed while loading: that answer is stale.
    if (!mounted || key != _key) return;

    setState(() {
      _loadingUoms = false;
      _uomsKey = key;
      _uoms = uoms;
      _uom = uoms.length == 1 ? uoms.first : null;
    });
  }

  String get _itemNumber => getItemNumber(
        article: _article.text.trim(),
        uom: _uom ?? '',
        shade: _shade.text.trim(),
      );

  Future<void> _check() async {
    // A Shade typed then Check pressed at once: load its UOMs first.
    if (_key != _uomsKey) await _loadUoms();

    if (!mounted || !(_formKey.currentState?.validate() ?? false)) return;

    final itemNumber = _itemNumber;
    final requested = num.parse(_quantity.text.trim());

    final stock = await Api.checkBranchStock(
      itemNumber: itemNumber,
      branchPlant: mtsBranchPlant,
    );

    if (!mounted) return;

    setState(() {
      _requested = requested;
      _checkedItem = itemNumber;
      _outcome = stock == null
          ? _Outcome.failed
          : stock.available >= requested
              ? _Outcome.available
              : _Outcome.short;
    });
  }

  /// Clears every field, the UOMs and the result, and puts the cursor back
  /// in Article.
  void _reset() {
    _uomDebounce?.cancel();

    // Each clear() fires a listener; clear first, then reset the state.
    _article.clear();
    _shade.clear();
    _quantity.clear();

    setState(() {
      _uoms = null;
      _uom = null;
      _uomsKey = '';
      _loadingUoms = false;
      _outcome = _Outcome.none;
      _requested = 0;
      _checkedItem = '';
      _resetCount++;
    });

    _formKey.currentState?.reset();
  }

  /// Bumped by [_reset], to rebuild the form (clearing errors) and focus
  /// Article again.
  int _resetCount = 0;

  @override
  Widget build(BuildContext context) {
    final fields = <Widget>[
      _TextInput(
        key: ValueKey('article$_resetCount'),
        controller: _article,
        label: 'Article',
        maxLength: 7,
        autofocus: true,
      ),
      _TextInput(
        controller: _shade,
        label: 'Shade',
        onSubmitted: _loadUoms,
      ),
      _UomDropdown(
        uoms: _uoms,
        value: _uom,
        loading: _loadingUoms,
        onChanged: (uom) => setState(() {
          _uom = uom;
          _outcome = _Outcome.none;
        }),
      ),
      _TextInput(
        controller: _quantity,
        label: 'Quantity',
        hint: '10',
        isQuantity: true,
        onSubmitted: _check,
      ),
    ];

    return AdaptiveDialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _Header(),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      LayoutBuilder(
                        builder: (context, constraints) {
                          const flexes = [2, 3, 3, 2];

                          Widget row(int from, int to) => Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  for (var i = from; i < to; i++) ...[
                                    if (i > from) const SizedBox(width: 12),
                                    Expanded(
                                      flex: flexes[i],
                                      child: fields[i],
                                    ),
                                  ],
                                ],
                              );

                          // All four side by side; two by two on a phone.
                          if (constraints.maxWidth >= 560) {
                            return row(0, 4);
                          }

                          return Column(
                            children: <Widget>[row(0, 2), row(2, 4)],
                          );
                        },
                      ),
                      ListenableBuilder(
                        listenable: Listenable.merge([_article, _shade]),
                        builder: (context, _) =>
                            _ItemPreview(itemNumber: _itemNumber),
                      ),
                      const SizedBox(height: 16),
                      if (_outcome != _Outcome.none) ...[
                        _ResultCard(
                          outcome: _outcome,
                          requested: _requested,
                          itemNumber: _checkedItem,
                        ),
                        const SizedBox(height: 12),
                      ],
                      const _CustomerCareNote(),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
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
              ),
            ],
          ),
        ),
      ),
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

InputDecoration _decoration(String label, {String? hint, Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      counterText: '',
      isDense: true,
      suffixIcon: suffix,
      helperText: ' ', // Room for the error, so the row does not jump.
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: VardhmanColors.red, width: 1.5),
      ),
    );

class _TextInput extends StatelessWidget {
  const _TextInput({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.maxLength,
    this.autofocus = false,
    this.isQuantity = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final int? maxLength;
  final bool autofocus;
  final bool isQuantity;
  final Future<void> Function()? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      maxLength: maxLength,
      textInputAction: TextInputAction.next,
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      keyboardType: isQuantity
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: <TextInputFormatter>[
        if (isQuantity)
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
        else ...[
          FilteringTextInputFormatter.deny(RegExp(r'\s')),
          UpperCaseTextFormatter(),
        ],
      ],
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return 'Required';
        if (isQuantity) {
          final quantity = num.tryParse(text);
          if (quantity == null || quantity <= 0) return 'Enter a quantity';
        }
        return null;
      },
      decoration: _decoration(label, hint: hint),
    );
  }
}

/// UOMs JDE has for the Article / Shade: one is set and locked, several are
/// a choice, as on the order forms.
class _UomDropdown extends StatelessWidget {
  const _UomDropdown({
    required this.uoms,
    required this.value,
    required this.loading,
    required this.onChanged,
  });

  final List<String>? uoms;
  final String? value;
  final bool loading;
  final ValueChanged<String?> onChanged;

  static String _label(String uom) {
    final description = Get.isRegistered<OrderReviewController>()
        ? Get.find<OrderReviewController>().getUomDescription(uom).trim()
        : '';

    return description.isEmpty ? uom : '$uom - $description';
  }

  @override
  Widget build(BuildContext context) {
    final options = uoms ?? const <String>[];
    final locked = options.length <= 1;

    return DropdownButtonFormField<String>(
      // Rebuilt when the options change, so a stale choice is dropped.
      key: ValueKey(options.join('|')),
      initialValue: value,
      isExpanded: true,
      isDense: true,
      onChanged: locked || loading ? null : onChanged,
      validator: (_) {
        if (loading) return 'Loading UOMs';
        if (uoms == null) return 'Enter Article and Shade';
        if (options.isEmpty) return 'No UOM in JDE';
        if (value == null) return 'Pick a UOM';
        return null;
      },
      items: <DropdownMenuItem<String>>[
        for (final uom in options)
          DropdownMenuItem(
            value: uom,
            child: Text(_label(uom), overflow: TextOverflow.ellipsis),
          ),
      ],
      hint: Text(
        loading
            ? 'Loading…'
            : uoms == null
                ? 'Article + Shade first'
                : options.isEmpty
                    ? 'No UOM found'
                    : 'Select',
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13),
      ),
      decoration: _decoration(
        'UOM',
        suffix: loading
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : null,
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
