import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/app/theme_variants.dart';

/// An invoice PDF shown in the portal (web): the browser's own PDF viewer in
/// an iframe, from a blob URL of the [bytes]. Download saves it as
/// [fileName]; the cross closes it. Not pdfrx: its 1.0.x does not build on
/// the current Flutter.
class InvoicePdfDialog extends StatefulWidget {
  const InvoicePdfDialog({
    super.key,
    required this.bytes,
    required this.fileName,
  });

  final Uint8List bytes;

  final String fileName;

  @override
  State<InvoicePdfDialog> createState() => _InvoicePdfDialogState();
}

class _InvoicePdfDialogState extends State<InvoicePdfDialog> {
  late final String _url = html.Url.createObjectUrlFromBlob(
    html.Blob(<Object>[widget.bytes], 'application/pdf'),
  );

  @override
  void dispose() {
    html.Url.revokeObjectUrl(_url);

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    final theme = ThemeVariants.current;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        // Most of the screen, up to 1400 wide: an A4 page reads at full width.
        width: size.width * .96 > 1400 ? 1400 : size.width * .96,
        height: size.height * .94,
        child: Column(
          children: <Widget>[
            // Header in the active theme: its colour and background image,
            // as the Stock Check header.
            ThemeBackdrop(
              variant: theme,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: theme.primaryFill(),
                      ),
                      child: const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.fileName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: theme.primary,
                      ),
                      onPressed: () => FileSaver.instance.saveFile(
                        name: widget.fileName,
                        bytes: widget.bytes,
                      ),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Download'),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: HtmlElementView.fromTagName(
                tagName: 'iframe',
                onElementCreated: (element) {
                  final iframe = element as html.IFrameElement
                    ..src = _url
                    ..style.border = 'none'
                    ..style.width = '100%'
                    ..style.height = '100%';

                  iframe.title = widget.fileName;
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
