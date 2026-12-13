// Web implementation of Web Push: registers the service worker, asks for the
// notification permission and hands back the browser's subscription keys.
//
// Lives behind a conditional import because `dart:js_interop` does not exist on
// the VM (tests) or on desktop builds — same pattern as `export_service.dart`.

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// VAPID public key. Its private half is the `VAPID_PRIVATE_KEY` secret of the
/// `send-push` Edge Function and must never ship to a browser.
const _vapidPublicKey =
    'BKcIPVEMa68tCYRVEa5TsZE0LGWHBz2XZvUSSkwFkKmxGnYusDrm_bkKBeP2ytrDTDF1F0rN1UhBbWXTEtk1R3Q';

typedef Subscription = ({String endpoint, String p256dh, String auth});

/// `PushManager` is missing in an iOS Safari tab (it only appears after the app
/// is added to the Home Screen), so this is the honest capability check.
bool get isSupported => web.window.hasProperty('PushManager'.toJS).toDart;

/// True when running as an installed app rather than a browser tab.
bool get isInstalled => web.window.matchMedia('(display-mode: standalone)').matches;

/// Whether this browser was already asked. Private mode cannot remember, so it
/// reports "asked" and the app does not nag on every load.
bool get wasAsked {
  try {
    return web.window.localStorage.getItem('ccs_push_asked') == '1';
  } catch (_) {
    return true;
  }
}

void markAsked() {
  try {
    web.window.localStorage.setItem('ccs_push_asked', '1');
  } catch (_) {}
}

/// Opens Chrome's install prompt, using the event stashed by `index.html`.
/// Returns false when the browser never offered one (or it was already used).
Future<bool> promptInstall() async {
  final event = web.window.getProperty<JSObject?>('ccsInstall'.toJS);
  if (event == null) return false;
  try {
    await event.callMethod<JSPromise<JSAny?>>('prompt'.toJS).toDart;
  } catch (_) {
    return false;
  } finally {
    // The event is single-use; a second prompt() would reject.
    web.window.setProperty('ccsInstall'.toJS, null);
  }
  return true;
}

/// Registers the worker without asking for anything. Browsers only treat the
/// page as an installable app once a worker exists, so this runs on app start —
/// not just when a student taps Enable.
Future<void> ensureWorker() async {
  try {
    await web.window.navigator.serviceWorker.register('sw.js'.toJS).toDart;
  } catch (_) {}
}

/// The subscription this browser already holds, without prompting for anything.
/// Chrome rotates endpoints, so the saved row is refreshed from this on each open.
Future<Subscription?> current() async {
  if (!isSupported) return null;
  try {
    final registration =
        await web.window.navigator.serviceWorker.getRegistration().toDart;
    final sub = await registration?.pushManager.getSubscription().toDart;
    return sub == null ? null : _toRow(sub);
  } catch (_) {
    return null;
  }
}

/// Registers the worker, asks for permission and subscribes this browser.
/// Must run inside a tap: browsers reject the permission prompt otherwise.
Future<Subscription?> subscribe() async {
  if (!isSupported) return null;
  try {
    // Permission first: iOS only honours the prompt inside the tap that got here.
    final permission = await web.Notification.requestPermission().toDart;
    if (permission.toDart != 'granted') return null;

    await ensureWorker();
    // `ready` resolves once the worker is active — subscribe() throws before that.
    final registration =
        await web.window.navigator.serviceWorker.ready.toDart;
    final manager = registration.pushManager;
    final existing = await manager.getSubscription().toDart;
    final sub = existing ??
        await manager
            .subscribe(web.PushSubscriptionOptionsInit(
              userVisibleOnly: true,
              applicationServerKey: _vapidKeyBytes().toJS,
            ))
            .toDart;
    return _toRow(sub);
  } catch (_) {
    return null;
  }
}

Uint8List _vapidKeyBytes() =>
    base64Url.decode(base64Url.normalize(_vapidPublicKey));

Subscription? _toRow(web.PushSubscription sub) {
  final p256dh = sub.getKey('p256dh')?.toDart.asUint8List();
  final auth = sub.getKey('auth')?.toDart.asUint8List();
  if (p256dh == null || auth == null) return null;
  return (
    endpoint: sub.endpoint,
    p256dh: base64Url.encode(p256dh).replaceAll('=', ''),
    auth: base64Url.encode(auth).replaceAll('=', ''),
  );
}
