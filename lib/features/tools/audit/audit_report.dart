import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import 'audit_api.dart';

/// The web shows the report HTML in an `<iframe srcDoc>` wrapped by
/// getIframeContent(). The desktop app has no web view, so the same document
/// is opened in the user's browser (where it can also be printed) or saved
/// through the native Save dialog.

/// getIframeContent() from the three modals, byte for byte apart from the
/// per-audit title and link colour.
String buildReportDocument(AuditKind kind, String reportHtml, String url, {required bool dark}) {
  final title = switch (kind) {
    AuditKind.seo => 'SEO Audit Report',
    AuditKind.performance => 'Performance Audit Report',
    AuditKind.accessibility => 'Accessibility Audit Report',
  };
  final link = kind == AuditKind.performance ? (dark ? '#34d399' : '#059669') : (dark ? '#60a5fa' : '#2563eb');
  String d(String a, String b) => dark ? a : b;
  return '''<!DOCTYPE html>
<html lang="en" ${dark ? 'data-theme="dark"' : ''}>
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>$title - $url</title>
  <style>
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 20px;
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;
      line-height: 1.6;
      background: ${d('#111827', '#ffffff')};
      color: ${d('#f3f4f6', '#333333')};
    }
    a { color: $link; }
    table {
      border-collapse: collapse;
      width: 100%;
    }
    th {
      background: ${d('#1f2937', '#f9fafb')};
      color: ${d('#e5e7eb', '#111827')};
      border: 1px solid ${d('#374151', '#e5e7eb')};
      padding: 8px 12px;
    }
    td {
      border: 1px solid ${d('#374151', '#e5e7eb')};
      padding: 8px 12px;
      color: ${d('#d1d5db', '#374151')};
    }
    tr:nth-child(even) td {
      background: ${d('#1f2937', '#f9fafb')};
    }
    tr:hover td {
      background: ${d('#374151', '#f3f4f6')};
    }
    h1, h2, h3, h4, h5, h6 {
      color: ${d('#f9fafb', '#111827')};
    }
    .card, [class*="card"], [class*="panel"], [class*="box"] {
      background: ${d('#1f2937', '#ffffff')} !important;
      border-color: ${d('#374151', '#e5e7eb')} !important;
      color: ${d('#d1d5db', '#374151')} !important;
    }
    @media print {
      body { margin: 0; padding: 10mm; }
      .no-print { display: none !important; }
      @page { margin: 10mm; }
    }
  </style>
</head>
<body>
  $reportHtml
</body>
</html>''';
}

String reportFileStem(AuditKind kind) => switch (kind) {
      AuditKind.seo => 'seo-audit-report',
      AuditKind.performance => 'performance-audit-report',
      AuditKind.accessibility => 'accessibility-audit-report',
    };

/// Writes [document] to a temp file and opens it in the default browser.
Future<bool> openReportInBrowser(String document, String stem) async {
  final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}woxelo-audit-reports');
  await dir.create(recursive: true);
  final file = File('${dir.path}${Platform.pathSeparator}$stem-${DateTime.now().millisecondsSinceEpoch}.html');
  await file.writeAsString(document, flush: true);
  return AppLinks.openExternal(Uri.file(file.path).toString());
}

/// The native Save dialog for an HTML file. Null when cancelled.
Future<Uri?> saveReportHtml(String html, String fileName) => FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(html)),
      mimeType: 'text/html',
      dialogTitle: 'Save audit report'.tr,
      type: FileType.custom,
      allowedExtensions: const ['html'],
    );
