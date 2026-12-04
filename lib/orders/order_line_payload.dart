import 'dart:typed_data';

import 'package:vardhman_b2b/api/api.dart';

/// ColorRemark of a Bulk or DTM line, as sent to ORCH55CreateStagingData:
/// second light source, Color/Style No. (DTM only), the line's remark (with
/// "TC Required" for a TC line), L, request type and end use, joined by "|".
/// Shared by New Order and Reorder so both send the same text.
String orderLineColorRemark({
  required String secondLightSource,
  String colorName = '',
  required String remark,
  String l = '',
  String requestType = '',
  String endUse = '',
}) =>
    [
      if (secondLightSource.trim().isNotEmpty) secondLightSource,
      if (colorName.trim().isNotEmpty) colorName,
      if (remark.isNotEmpty) remark,
      if (l.trim().isNotEmpty) l,
      if (requestType.isNotEmpty) requestType,
      if (endUse.isNotEmpty) endUse,
    ].join('|');

/// Attaches the PO document to a Bulk or DTM order before it is submitted
/// (JDE media object on line 1001, supplemental data, mail to the
/// Bulk/DTM addresses). [b2bOrderNumber] is e.g. B2BB<orderNumber>.
Future<void> uploadPoDocument({
  required int orderNumber,
  required String b2bOrderNumber,
  required Uint8List fileBytes,
  required String fileName,
  required String soldToNumber,
  required String userName,
}) async {
  final emails = await Api.fetchBulkDtmEmailAddresses();

  await Api.uploadMediaAttachment(
    fileBytes: fileBytes,
    fileName: fileName,
    moKey: 'QTX|QT|||$orderNumber|$soldToNumber|1001|',
    moStructure: 'GT00092',
    version: 'VYTL0016',
    formName: 'P00092_W00092D',
  );

  await Api.supplementalDataEntry(
    databaseCode: 'QTX',
    dataType: 'QT',
    orderNumber: orderNumber,
    lineNumber: 1001,
    b2bOrderNumber: b2bOrderNumber,
    soldToNumber: soldToNumber,
    userName: userName,
  );

  await Api.supplementalDataWrapper(
    databaseCode: 'QTX',
    dataType: 'QT',
    orderNumber: orderNumber,
    lineNumber: 1001,
    soldTo: soldToNumber,
    emailAddresses: emails,
    fileType: 'PO Document',
  );
}
