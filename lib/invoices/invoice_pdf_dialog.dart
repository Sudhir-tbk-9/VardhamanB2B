import 'dart:developer';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/invoices/invoice_pdf_button.dart';

/// An invoice PDF shown in the portal (web): opens at once with a skeleton
/// page while [load] fetches the PDF, then the browser's own PDF viewer in
/// an iframe, from a blob URL of the bytes. Download saves it as [fileName];
/// the cross closes it, also while loading (a late reply is then ignored).
/// No PDF: closes with "Invoice not found" / "Invoice server not reachable".
/// Not pdfrx: its 1.0.x does not build on the current Flutter.
class InvoicePdfDialog extends StatefulWidget {
  const InvoicePdfDialog({
    super.key,
    required this.fileName,
    required this.load,
  });

  final String fileName;

  final Future<Uint8List?> Function() load;

  @override
  State<InvoicePdfDialog> createState() => _InvoicePdfDialogState();
}

class _InvoicePdfDialogState extends State<InvoicePdfDialog> {
  Uint8List? _bytes;

  String? _url;

  @override
  void initState() {
    super.initState();

    _load();
  }

  Future<void> _load() async {
    Uint8List? bytes;
    var unreachable = false;

    try {
      bytes = await widget.load();
    } on InvoiceServerUnreachable catch (e) {
      log('Invoice PDF server not reachable: $e');
      unreachable = true;
    }

    log('Invoice PDF ${widget.fileName}: '
        '${bytes != null ? 'found' : 'not found'}');

    // Closed while loading: the user has moved on, nothing to show.
    if (!mounted) return;

    if (bytes == null) {
      Navigator.of(context).pop();

      if (unreachable) {
        InvoicePdfButton.showServerUnreachable();
      } else {
        InvoicePdfButton.showNotFound();
      }

      return;
    }

    setState(() {
      _bytes = bytes;
      _url = html.Url.createObjectUrlFromBlob(
        html.Blob(<Object>[bytes!], 'application/pdf'),
      );
    });
  }

  @override
  void dispose() {
    if (_url != null) html.Url.revokeObjectUrl(_url!);

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    final theme = ThemeVariants.current;

    final bytes = _bytes;
    final url = _url;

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
                    // Off until the PDF is there.
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: theme.primary,
                        disabledBackgroundColor: Colors.white54,
                        disabledForegroundColor: Colors.black38,
                      ),
                      onPressed: bytes == null
                          ? null
                          : () => FileSaver.instance.saveFile(
                                name: widget.fileName,
                                bytes: bytes,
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
              child: url == null
                  ? const _PdfSkeleton()
                  : HtmlElementView.fromTagName(
                      tagName: 'iframe',
                      onElementCreated: (element) {
                        final iframe = element as html.IFrameElement
                          ..src = url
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

/// A pulsing grey invoice page (title, address blocks, table rows, totals)
/// shown while the PDF loads.
class _PdfSkeleton extends StatefulWidget {
  const _PdfSkeleton();

  @override
  State<_PdfSkeleton> createState() => _PdfSkeletonState();
}

class _PdfSkeletonState extends State<_PdfSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();

    super.dispose();
  }

  static Widget _bar(double widthFactor, {double height = 12}) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFE2E2E2),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF2F2F2),
      child: Semantics(
        label: 'Loading invoice PDF',
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: FadeTransition(
              opacity: Tween<double>(begin: .45, end: 1).animate(_pulse),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 720),
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(color: Color(0x1F000000), blurRadius: 8),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: <Widget>[
                    _bar(.4, height: 22),
                    _bar(.25),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 32,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            spacing: 10,
                            children: <Widget>[_bar(.9), _bar(.7), _bar(.8)],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            spacing: 10,
                            children: <Widget>[_bar(.8), _bar(.9), _bar(.6)],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _bar(1, height: 26),
                    for (var i = 0; i < 7; i++) _bar(i.isEven ? 1 : .95),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: 220,
                        child: Column(
                          spacing: 10,
                          children: <Widget>[
                            _bar(1),
                            _bar(.8),
                            _bar(1, height: 18),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
