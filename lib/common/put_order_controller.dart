import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
// Not exported by get: needed to move GetX's route link, see below.
// ignore: implementation_imports
import 'package:get/get_navigation/src/dialog/dialog_route.dart';

/// [Get.put] for an order screen's controller (Bulk, DTM, Labdip, Sampling
/// entry) put while a dialog is closing: Stock Check, Reorder, the segment
/// dialog.
///
/// GetX links each put to the last dialog route created, and deletes it
/// when that dialog is disposed. With go_router nothing moves the link back
/// when a dialog closes, so a controller put just after closing one was
/// deleted about 200 ms later, under the order screen opened next
/// ("BulkEntryController" not found). These flows delete the old
/// controller themselves before putting a new one, so the new one is
/// linked to a route that is never shown, and so never deleted by GetX.
T putOrderController<T>(T controller) {
  GetDialogRoute<void>(
    pageBuilder: (_, __, ___) => const SizedBox.shrink(),
  );

  return Get.put<T>(controller);
}
