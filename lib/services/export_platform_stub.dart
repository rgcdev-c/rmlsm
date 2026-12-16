// Fallback used on non-web targets (Windows desktop builds via `run.ps1 windows`).
// Browser download and print APIs do not exist there, so these are no-ops that
// report failure to the caller instead of pretending the action succeeded.

import 'dart:typed_data';

bool get isSupported => false;

bool downloadTextFile(String fileName, String content, String mimeType) => false;

bool downloadBinaryFile(String fileName, Uint8List bytes, String mimeType) => false;

bool printHtmlDocument(String title, String bodyHtml) => false;

final Map<String, String> _memoryStorage = {};

String? readLocalStorage(String key) => _memoryStorage[key];

void writeLocalStorage(String key, String value) {
  _memoryStorage[key] = value;
}

void removeLocalStorage(String key) {
  _memoryStorage.remove(key);
}
