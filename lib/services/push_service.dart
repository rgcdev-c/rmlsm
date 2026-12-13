import 'push_platform_stub.dart'
    if (dart.library.js_interop) 'push_platform_web.dart' as platform;
import 'supabase_service.dart';

/// Web Push enrollment. The browser half lives in `push_platform_web.dart`;
/// this file is only the part that touches Supabase.
class PushService {
  static bool get isSupported => platform.isSupported;

  /// Running as an installed app rather than a browser tab (iOS gate).
  static bool get isInstalled => platform.isInstalled;

  static Future<bool> hasSubscription() => platform.hasSubscription();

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
