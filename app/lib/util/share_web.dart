import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'share.dart';

Future<ShareResult> shareLink(String url, {required String title}) async {
  final navigator = web.window.navigator;
  // Phones (and some desktop browsers) have a share menu: WhatsApp, Instagram, messages, ...
  if ((navigator as JSObject).has('share')) {
    try {
      await navigator.share(web.ShareData(title: title, url: url)).toDart;
      return ShareResult.shared;
    } catch (e) {
      // The player closed the menu
      if (e.toString().contains('AbortError')) return ShareResult.cancelled;
    }
  }
  return copyLink(url);
}
