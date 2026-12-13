// Fallback for targets without the Web Push API (VM tests, desktop builds).
// Mirrors `push_platform_web.dart` so the shared code has one shape to call.

typedef Subscription = ({String endpoint, String p256dh, String auth});

bool get isSupported => false;

bool get isInstalled => false;

Future<Subscription?> current() async => null;

/// No service worker off the web.
Future<void> ensureWorker() async {}

bool get wasAsked => true;

void markAsked() {}

/// Nothing to install off the web.
Future<bool> promptInstall() async => false;

Future<Subscription?> subscribe() async => null;
