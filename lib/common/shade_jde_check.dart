import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/constants.dart';

/// Shade rule of the order forms (Bulk, DTM, Labdip, Sampling): the Shade is
/// one of the article's shades, or a typed shade JDE has under any article
/// (F4101.SEG3), mapped to the article or not. Random text is refused.
class ShadeJdeCheck {
  ShadeJdeCheck({this.blockSwt = false, this.skipShades = const []});

  /// SWT shades are never taken as typed shades (Bulk does not offer them).
  final bool blockSwt;

  /// Shades the form never offers; refused when typed too.
  final List<String> skipShades;

  /// Typed shades JDE has, so each is asked once.
  final _shadesInJde = <String>{};

  /// Typed text JDE does not have, so each is asked once.
  final _notInJde = <String>{};

  /// Whether [shade] is a JDE shade (under any article); null when JDE
  /// could not be asked.
  Future<bool?> isJdeShade(String shade) async {
    final trimmed = shade.trim();

    if (trimmed.isEmpty ||
        skipShades.contains(trimmed) ||
        (blockSwt && trimmed.startsWith('SWT'))) {
      return false;
    }

    if (_shadesInJde.contains(trimmed)) {
      return true;
    }

    if (_notInJde.contains(trimmed)) {
      return false;
    }

    final exists = await Api.shadeExists(trimmed);

    if (exists == true) {
      _shadesInJde.add(trimmed);
    } else if (exists == false) {
      _notInJde.add(trimmed);
    }

    return exists;
  }

  int _typedRequest = 0;

  /// For the Shade dropdown while the user types: whether the typed text is
  /// offered as an option. Asks JDE once typing pauses, so not once per key;
  /// text JDE does not have is not offered ("No record found").
  Future<bool> offersTyped(String shade) async {
    final request = ++_typedRequest;

    final trimmed = shade.trim();

    if (!_shadesInJde.contains(trimmed) && !_notInJde.contains(trimmed)) {
      await Future<void>.delayed(const Duration(milliseconds: 400));

      // A newer keystroke asks instead.
      if (request != _typedRequest) {
        return false;
      }
    }

    return await isJdeShade(trimmed) == true;
  }

  /// Add Line / Update: true when [shade] is one of [articleShades] or a JDE
  /// shade; otherwise shows why and returns false.
  Future<bool> allowsForLine({
    required String shade,
    required String article,
    required List<String> articleShades,
  }) async {
    final trimmed = shade.trim();

    if (articleShades.contains(trimmed)) {
      return true;
    }

    final exists = await isJdeShade(trimmed);

    if (exists == true) {
      debugPrint('[SHADES] $trimmed is not a listed shade of $article but is '
          'in JDE: allowed');

      return true;
    }

    debugPrint('[SHADES] Add Line refused: $trimmed is not in JDE '
        '(${exists == null ? 'JDE not reachable' : 'no F4101 row'})');

    showNotFound(trimmed, couldNotCheck: exists == null);

    return false;
  }

  static void showNotFound(String shade, {bool couldNotCheck = false}) {
    toastification.show(
      autoCloseDuration: Duration(seconds: 4),
      primaryColor: VardhmanColors.red,
      title: Text(
        couldNotCheck
            ? 'Could not check shade $shade in JDE. Please retry.'
            : 'Shade $shade not found in JDE. Pick one from the list or '
                'enter a valid shade.',
      ),
    );
  }

  static void showNotMapped(String shade, String article) {
    toastification.show(
      autoCloseDuration: Duration(seconds: 4),
      primaryColor: VardhmanColors.orange,
      title: Text(
        'Shade $shade is not mapped to article $article. '
        'Please choose the UOM',
      ),
    );
  }
}
