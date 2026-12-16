// Web implementation of file download and printing.
//
// Downloads are produced from an in-memory Blob and handed to the browser via a
// synthetic anchor click, so nothing leaves the user's machine. Printing opens a
// standalone document containing clean, print-styled HTML rather than trying to
// print the Flutter canvas, which rasterises poorly.

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool get isSupported => true;

bool downloadTextFile(String fileName, String content, String mimeType) {
  try {
    // Prefixing the UTF-8 BOM keeps Excel from mangling accented names on open.
    final parts = <JSAny>['﻿$content'.toJS];
    final blob = web.Blob(parts.toJS, web.BlobPropertyBag(type: mimeType));
    final url = web.URL.createObjectURL(blob);

    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = fileName
      ..style.display = 'none';

    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
    return true;
  } catch (_) {
    return false;
  }
}

bool downloadBinaryFile(String fileName, Uint8List bytes, String mimeType) {
  try {
    final parts = <JSAny>[bytes.toJS];
    final blob = web.Blob(parts.toJS, web.BlobPropertyBag(type: mimeType));
    final url = web.URL.createObjectURL(blob);

    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = fileName
      ..style.display = 'none';

    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
    return true;
  } catch (_) {
    return false;
  }
}

String? readLocalStorage(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeLocalStorage(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {}
}

void removeLocalStorage(String key) {
  try {
    web.window.localStorage.removeItem(key);
  } catch (_) {}
}

/// Prints [bodyHtml] via a hidden same-page iframe so the browser never opens a new tab.
bool printHtmlDocument(String title, String bodyHtml) {
  try {
    const frameId = 'ccs-lms-print-frame';
    web.document.getElementById(frameId)?.remove();

    final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement
      ..id = frameId
      ..style.position = 'fixed'
      ..style.right = '0'
      ..style.bottom = '0'
      ..style.width = '0'
      ..style.height = '0'
      ..style.border = '0'
      ..style.visibility = 'hidden';

    web.document.body?.appendChild(iframe);
    final doc = iframe.contentDocument;
    if (doc == null) {
      iframe.remove();
      return false;
    }

    doc.open();
    doc.write(_wrapPrintable(title, bodyHtml).toJS);
    doc.close();
    return true;
  } catch (_) {
    return false;
  }
}

/// Wraps report markup in an A4 print stylesheet and auto-opens the print dialog
/// once the document has finished laying out.
String _wrapPrintable(String title, String bodyHtml) {
  return '''<!doctype html>
<html>
<head>
<meta charset="utf-8">
<title>$title</title>
<style>
  @page { size: A4 portrait; margin: 14mm; }
  * { box-sizing: border-box; }
  body {
    font-family: "Segoe UI", Inter, Helvetica, Arial, sans-serif;
    color: #0f172a;
    margin: 0;
    font-size: 11px;
  }
  .letterhead { text-align: center; margin-bottom: 14px; }
  .letterhead .inst { font-size: 13px; font-weight: 700; letter-spacing: .08em; color: #0d9488; }
  .letterhead .doc { font-size: 12px; font-weight: 700; margin-top: 3px; }
  .letterhead .dept { font-size: 10px; color: #64748b; margin-top: 2px; }
  hr { border: none; border-top: 1.5px solid #0f172a; margin: 12px 0 16px; }
  table.meta { width: 100%; border-collapse: collapse; margin-bottom: 18px; }
  table.meta td { padding: 2px 4px; font-size: 10.5px; }
  table.meta td.label { font-weight: 700; color: #475569; width: 13%; }
  table.meta td.value { font-weight: 700; width: 37%; }
  table.grid { width: 100%; border-collapse: collapse; }
  table.grid th, table.grid td {
    border: 0.8px solid #0f172a;
    padding: 4px 5px;
    font-size: 10px;
  }
  table.grid th { background: #f1f5f9; font-weight: 700; text-align: center; }
  table.grid td.c { text-align: center; }
  table.grid tbody tr:nth-child(even) { background: #fafafa; }
  .sigs { display: flex; justify-content: space-between; margin-top: 46px; }
  .sig { width: 44%; }
  .sig .name { font-size: 10.5px; font-weight: 700; }
  .sig .rule { border-top: 1px solid #0f172a; margin-top: 2px; }
  .sig .role { font-size: 9.5px; color: #64748b; margin-top: 3px; }
  .footnote { margin-top: 20px; font-size: 9px; color: #64748b; }
  @media print { .no-print { display: none !important; } }
</style>
</head>
<body onload="window.focus(); window.print();">
$bodyHtml
</body>
</html>''';
}
