import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Embed the report fonts so names and punctuation survive offline export.
Future<pw.Document> createCaseReport() async {
  Future<pw.Font> load(String style) async {
    final bytes = await rootBundle.load(
      'assets/report_fonts/roboto-$style.ttf',
    );
    return pw.Font.ttf(bytes);
  }

  final fonts = await Future.wait([
    load('regular'),
    load('bold'),
    load('italic'),
  ]);
  return pw.Document(
    theme: pw.ThemeData.withFont(
      base: fonts[0],
      bold: fonts[1],
      italic: fonts[2],
    ),
  );
}

/// Keep the header light enough to print legibly in grayscale.
pw.Widget reportHeading(String title) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Text(
      'SAVEETHA DENTAL COLLEGE & HOSPITAL',
      style: pw.TextStyle(
        fontSize: 10,
        fontWeight: pw.FontWeight.bold,
        color: const PdfColor.fromInt(0xFF641832),
      ),
    ),
    pw.SizedBox(height: 6),
    pw.Text(
      title,
      style: pw.TextStyle(fontSize: 21, fontWeight: pw.FontWeight.bold),
    ),
    pw.SizedBox(height: 4),
    pw.Text(
      'Saveetha Oral Sentry',
      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
    ),
    pw.SizedBox(height: 10),
    pw.Divider(thickness: 1.5, color: const PdfColor.fromInt(0xFF641832)),
  ],
);
