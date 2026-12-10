/// Runtime switch. Development keeps [useMockData] on, so household
/// finances stay in SQLite and do not call the network.
///
/// Android emulators reach a host machine at 10.0.2.2. iOS simulator and
/// desktop builds can use localhost. [useMockData] stays on until that API is
/// available.
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.useMockData,
    required this.householdId,
  });

  /// Matches the version in pubspec.yaml. Backup files record this string.
  static const version = '1.0.0+1';

  final String apiBaseUrl;
  final bool useMockData;
  final String householdId;

  static const development = AppConfig(
    apiBaseUrl: 'http://localhost:8080',
    useMockData: true,
    householdId: 'household-demo',
  );
}
