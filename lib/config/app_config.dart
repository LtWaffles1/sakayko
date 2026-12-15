import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  const AppConfig({
    required this.appName,
    this.apiUrl,
  });

  final String appName;
  final String? apiUrl;

  factory AppConfig.fromEnvironment() {
    final appName = dotenv.env['SAKAYKO_APP_NAME']?.trim();
    final apiUrl = dotenv.env['SAKAYKO_API_URL']?.trim();

    return AppConfig(
      appName: appName == null || appName.isEmpty ? 'SakayKo' : appName,
      apiUrl: apiUrl == null || apiUrl.isEmpty ? null : apiUrl,
    );
  }
}
