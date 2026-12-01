import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../format.dart';
import 'save_io.dart' if (dart.library.js_interop) 'save_web.dart' as saver;

/// Exports de rapports : CSV (compatible Excel FR) et PDF.
class Exporter {
  static String stamp() => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  // ------------------------------------------------------------- CSV
  static Future<void> csv(String filename, List<String> headers, List<List<Object?>> rows) async {
    String cell(Object? v) {
      final s = v == null ? '' : (v is num ? v.toString().replaceAll('.', ',') : v.toString());
      return (s.contains(';') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final b = StringBuffer('﻿'); // BOM : accents corrects dans Excel
    b.writeln(headers.map(cell).join(';'));
    for (final r in rows) {
      b.writeln(r.map(cell).join(';'));
    }
    await saver.saveBytes(Uint8List.fromList(utf8.encode(b.toString())), '$filename.csv', 'text/csv');
  }

  // ------------------------------------------------------------- PDF
  static const _navy = PdfColor.fromInt(0xFF0A2540);
  static const _primary = PdfColor.fromInt(0xFF635BFF);
  static const _muted = PdfColor.fromInt(0xFF8792A2);
  static const _border = PdfColor.fromInt(0xFFE3E8EE);
  static const _bg = PdfColor.fromInt(0xFFF6F9FC);

  /// Les polices PDF standard ne connaissent pas l'espace fine insécable.
  static String t(Object? v) => (v ?? '').toString().replaceAll(' ', ' ').replaceAll(' ', ' ').replaceAll('−', '-');

  static String m(num? amount, String currency) => t(money(amount, currency));

  static Future<void> pdf({
    required String filename,
    required String title,
    String? subtitle,
    List<PdfKpi> kpis = const [],
    List<PdfSection> sections = const [],
  }) async {
    final doc = pw.Document(title: title, author: 'Goma Cash');
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 12),
                child: pw.Text(t(title), style: const pw.TextStyle(color: _muted, fontSize: 9)),
              ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              t('Goma Cash - généré le ${dateTime(DateTime.now())}'),
              style: const pw.TextStyle(color: _muted, fontSize: 8),
            ),
            pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(color: _muted, fontSize: 8)),
          ],
        ),
        build: (ctx) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Container(
                width: 26,
                height: 26,
                decoration: pw.BoxDecoration(color: _primary, borderRadius: pw.BorderRadius.circular(7)),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  'G',
                  style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 14),
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Text(
                'Goma Cash',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13, color: _navy),
              ),
              pw.Spacer(),
              pw.Text('Microfinance', style: const pw.TextStyle(color: _muted, fontSize: 9)),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Text(
            t(title),
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _navy),
          ),
          if (subtitle != null) ...[
            pw.SizedBox(height: 4),
            pw.Text(t(subtitle), style: const pw.TextStyle(color: _muted, fontSize: 10)),
          ],
          pw.SizedBox(height: 18),
          if (kpis.isNotEmpty)
            pw.Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in kpis)
                  pw.Container(
                    width: 160,
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      color: _bg,
                      border: pw.Border.all(color: _border),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(t(k.label), style: const pw.TextStyle(color: _muted, fontSize: 8.5)),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          t(k.value),
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13, color: _navy),
                        ),
                        if (k.sub != null) pw.Text(t(k.sub), style: const pw.TextStyle(color: _muted, fontSize: 8)),
                      ],
                    ),
                  ),
              ],
            ),
          for (final s in sections) ...[
            pw.SizedBox(height: 20),
            pw.Text(
              t(s.title),
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: _navy),
            ),
            pw.SizedBox(height: 8),
            if (s.rows.isEmpty)
              pw.Text('Aucune donnée', style: const pw.TextStyle(color: _muted, fontSize: 9))
            else
              pw.TableHelper.fromTextArray(
                headers: s.headers.map(t).toList(),
                data: s.rows.map((r) => r.map(t).toList()).toList(),
                border: null,
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: _muted),
                headerDecoration: const pw.BoxDecoration(color: _bg),
                cellStyle: const pw.TextStyle(fontSize: 8.5, color: _navy),
                rowDecoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.5)),
                ),
                cellAlignments: {for (final i in s.rightAligned) i: pw.Alignment.centerRight},
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
              ),
          ],
        ],
      ),
    );
    await saver.saveBytes(await doc.save(), '$filename.pdf', 'application/pdf');
  }
}

class PdfKpi {
  final String label, value;
  final String? sub;
  const PdfKpi(this.label, this.value, [this.sub]);
}

class PdfSection {
  final String title;
  final List<String> headers;
  final List<List<Object?>> rows;
  final Set<int> rightAligned;
  const PdfSection(this.title, this.headers, this.rows, {this.rightAligned = const {}});
}
