import '../../../core/utils/currency_catalog.dart';

class SettingsState {
  static const double defaultDailySpendLimit = 1000.0;

  final String? apiKey;
  final String currency;
  final double dailySpendLimit;
  final String dataLocation;
  final String? appVersion;
  final String? buildNumber;
  final bool checkingUpdates;
  final bool busyDataTransfer;

  const SettingsState({
    this.apiKey,
    this.currency = CurrencyCatalog.defaultSymbol,
    this.dailySpendLimit = defaultDailySpendLimit,
    this.dataLocation = '…',
    this.appVersion,
    this.buildNumber,
    this.checkingUpdates = false,
    this.busyDataTransfer = false,
  });

  String get versionLabel {
    if (appVersion == null) return 'Checking installed version…';
    return 'Version $appVersion ($buildNumber)';
  }

  SettingsState copyWith({
    String? apiKey,
    String? currency,
    double? dailySpendLimit,
    String? dataLocation,
    String? appVersion,
    String? buildNumber,
    bool? checkingUpdates,
    bool? busyDataTransfer,
  }) {
    return SettingsState(
      apiKey: apiKey ?? this.apiKey,
      currency: currency ?? this.currency,
      dailySpendLimit: dailySpendLimit ?? this.dailySpendLimit,
      dataLocation: dataLocation ?? this.dataLocation,
      appVersion: appVersion ?? this.appVersion,
      buildNumber: buildNumber ?? this.buildNumber,
      checkingUpdates: checkingUpdates ?? this.checkingUpdates,
      busyDataTransfer: busyDataTransfer ?? this.busyDataTransfer,
    );
  }
}
