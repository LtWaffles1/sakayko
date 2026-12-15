import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'config/app_config.dart';
import 'controllers/app_controller.dart';
import 'views/sakayko_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  final controller = AppController(config: AppConfig.fromEnvironment());
  runApp(SakayKoApp(controller: controller));
}
