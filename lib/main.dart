import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:day_one_budget/app/app_bootstrap.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterCryptography.registerWith();
  runApp(const AppBootstrap());
}
