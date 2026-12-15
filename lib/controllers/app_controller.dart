import '../config/app_config.dart';
import '../models/sakayko_api.dart';

class AppController {
  AppController({
    required this.config,
    SakayKoApi? api,
  }) : api = api ?? SakayKoApi(baseUrl: config.apiUrl);

  final AppConfig config;
  final SakayKoApi api;
}
