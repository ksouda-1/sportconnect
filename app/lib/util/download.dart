// Saves a text file on the user's device. The web version is used in the browser;
// the stub is used in tests (and until the mobile app gets its own in Project II).
export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
