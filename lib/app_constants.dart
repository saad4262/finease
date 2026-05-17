class AppConstants {
  static const String appName = 'FinEase';
  static const String currencyCode = 'PKR';
  static const String countryName = 'Pakistan';

  static const String demoEmail = 'demo@finease.app';
  static const String demoPassword = 'FineaseDemo123!';
  static const String adminEmail = 'admin@finease.app';
  static const String adminPassword = 'FineaseAdmin123!';

  // Gemini API key — used as the hardcoded fallback when the .env file
  // is not present or is not yet loaded (e.g. during a hot-reload).
  // The .env value overrides this at runtime when the app cold-starts.
  static const String geminiApiKey =
      'AIzaSyD_TJU-EyL_RcNf8Mc6TZuxQr9IpXoDU1A';

  // gemini-1.5-flash is the stable, fast model. Avoid the -latest suffix
  // because it can resolve to an unreleased preview and cause 404s.
static const String geminiModel = 'gemini-2.5-flash';

  static const List<String> budgetCategories = [
    'Electricity',
    'Groceries',
    'Education',
    'Transport',
    'Entertainment',
    'Healthcare',
    'Savings',
    'Others',
  ];

  static const List<Map<String, String>> developersInfo = [
    {
      'name': 'Abdul Ahad',
      'rollNumber': 'FA22-BSE-002',
      'linkedin': 'https://www.linkedin.com/in/abdul-ahad-66aba6250/',
    },
    {
      'name': 'Hafiz Abdullah Khaleeq',
      'rollNumber': 'FA22-BCS-005',
      'linkedin': 'https://www.linkedin.com/in/abdullah-khaleeq-8b6588225/',
    },
    {
      'name': 'Rehan Ali Ch',
      'rollNumber': 'FA22-BCS-104',
      'linkedin': 'https://www.linkedin.com/in/rehan-ali-ch-80313b256/',
    },
  ];
}
