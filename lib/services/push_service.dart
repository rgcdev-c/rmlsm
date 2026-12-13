import 'push_platform_stub.dart'
    if (dart.library.js_interop) 'push_platform_web.dart' as platform;
import 'supabase_service.dart';

/// Web Push enrollment. The browser half lives in `push_platform_web.dart`;
/// this file is only the part that touches Supabase.
class PushService {
  static bool get isSupported => platform.isSupported;

  /// Registers the service worker on app start — browsers only offer the install
  /// prompt once one exists, even for students who never enable notifications.
  static Future<void> ensureWorker() => platform.ensureWorker();

  /// Running as an installed app rather than a browser tab (iOS gate).
  static bool get isInstalled => platform.isInstalled;

  /// True once this browser was already asked, so the prompt appears once.
  static bool get wasAsked => platform.wasAsked;

  static void markAsked() => platform.markAsked();

  /// Best-effort install prompt. False means the browser has no saved prompt,
  /// so the caller should point at Chrome's ⋮ → "Install app" instead.
  static Future<bool> promptInstall() => platform.promptInstall();

  /// Re-saves a subscription this browser already has. Silent — no prompt, so
  /// it runs on every Student Home visit and repairs a rotated endpoint or a
  /// row the sender pruned. Returns true when the device is still subscribed.
  static Future<bool> syncExisting() async {
    final sub = await platform.current();
    if (sub == null) return false;
    await SupabaseService.instance.savePushSubscription(
      endpoint: sub.endpoint,
      p256dh: sub.p256dh,
      auth: sub.auth,
    );
    return true;
  }

  /// Must be called from a tap, or the browser drops the permission prompt.
  /// Returns false when the student declined or the browser is unsupported.
  static Future<bool> enable() async {
    final sub = await platform.subscribe();
    if (sub == null) return false;
    return SupabaseService.instance.savePushSubscription(
      endpoint: sub.endpoint,
      p256dh: sub.p256dh,
      auth: sub.auth,
    );
  }
}
