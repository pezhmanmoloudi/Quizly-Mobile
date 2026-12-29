class AppConfig {
  static const apiMode = String.fromEnvironment('API_MODE', defaultValue: 'mock');
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  static const isMock = apiMode != 'live';
}
