// Fallback used on non-web targets (Windows desktop builds via `run.ps1 windows`).
// Browser download and print APIs do not exist there, so these are no-ops that
// report failure to the caller instead of pretending the action succeeded.

bool get isSupported => false;

bool downloadTextFile(String fileName, String content, String mimeType) => false;

bool printHtmlDocument(String title, String bodyHtml) => false;
