import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:frontend_desktop/core/utils/receipt_pdf_format.dart';

void main() {
  test('roll receipt export uses a finite page height', () async {
    final pageFormat = receiptPdfExportFormat(
      PdfPageFormat.roll80,
      itemCount: 2,
      paymentCount: 1,
      hasLogo: false,
    );
    final document = pw.Document()
      ..addPage(
        pw.MultiPage(pageFormat: pageFormat, build: (_) => [pw.Text('Ticket')]),
      );

    expect(pageFormat.width, PdfPageFormat.roll80.width);
    expect(pageFormat.height.isFinite, isTrue);
    expect(await document.save(), isNotEmpty);
  });

  test('finite page formats remain unchanged for PDF export', () {
    expect(
      receiptPdfExportFormat(
        PdfPageFormat.a4,
        itemCount: 0,
        paymentCount: 0,
        hasLogo: false,
      ),
      PdfPageFormat.a4,
    );
  });
}
