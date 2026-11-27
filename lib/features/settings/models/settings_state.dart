import '../../../core/utils/currency_catalog.dart';

class SettingsState {
  final String? apiKey;
  final String currency;
  final String dataLocation;
  final String? appVersion;
  final String? buildNumber;
  final bool checkingUpdates;
  final bool busyDataTransfer;

  const SettingsState({
    this.apiKey,
    this.currency = CurrencyCatalog.defaultSymbol,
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
    String? dataLocation,
    String? appVersion,
    String? buildNumber,
    bool? checkingUpdates,
    bool? busyDataTransfer,
  }) {
    return SettingsState(
      apiKey: apiKey ?? this.apiKey,
      currency: currency ?? this.currency,
      dataLocation: dataLocation ?? this.dataLocation,
      appVersion: appVersion ?? this.appVersion,
      buildNumber: buildNumber ?? this.buildNumber,
      checkingUpdates: checkingUpdates ?? this.checkingUpdates,
      busyDataTransfer: busyDataTransfer ?? this.busyDataTransfer,
    );
  }
}
