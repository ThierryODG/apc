import 'package:pdf/pdf.dart';

PdfPageFormat receiptPdfExportFormat(
  PdfPageFormat format, {
  required int itemCount,
  required int paymentCount,
  required bool hasLogo,
}) {
  if (format.height.isFinite) return format;

  final estimatedContentHeightMm =
      75 + itemCount * 13 + paymentCount * 6 + (hasLogo ? 24 : 0);
  return format.copyWith(
    height:
        estimatedContentHeightMm * PdfPageFormat.mm +
        format.marginTop +
        format.marginBottom,
  );
}
