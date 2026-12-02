import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_client.dart';
import 'app.dart';
import 'state/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Flutter draws on a canvas; this adds the hidden page structure that screen readers need
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
  await initializeDateFormatting();

  final session = Session(ApiClient(), await SharedPreferences.getInstance());
  runApp(SportConnectApp(session: session));
  await session.start();
  session.startPolling();
}
