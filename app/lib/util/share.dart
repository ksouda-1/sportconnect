// Shares a link: the phone's share menu where the browser has one, otherwise a copy to the clipboard.
// The web version is used in the browser; the stub is used in tests.
import 'package:flutter/services.dart';

export 'share_stub.dart' if (dart.library.js_interop) 'share_web.dart';

enum ShareResult { shared, copied, cancelled }

/// The address of an app page, as the browser shows it (the app uses # routes).
String linkTo(String path) => Uri.base.replace(fragment: path).toString();

Future<ShareResult> copyLink(String url) async {
  await Clipboard.setData(ClipboardData(text: url));
  return ShareResult.copied;
}
