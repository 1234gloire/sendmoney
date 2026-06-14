// Opérateurs et corridors de transfert — partagés par les écrans remittance.
// Codes provider pawaPay confirmés via /v2/active-conf.

class RemitProvider {
  final String code;
  final String label;
  const RemitProvider(this.code, this.label);
}

const senegalProviders = <RemitProvider>[
  RemitProvider('ORANGE_SEN', 'Orange Money'),
  RemitProvider('FREE_SEN', 'Free Money'),
];

const congoProviders = <RemitProvider>[
  RemitProvider('MTN_MOMO_COG', 'MTN MoMo'),
  RemitProvider('AIRTEL_COG', 'Airtel Money'),
];

/// Un sens de transfert (tout ce qui change entre SEN→COG et COG→SEN).
class RemitCorridor {
  final String sendCountry;
  final String receiveCountry;
  final String sendCurrency;
  final String receiveCurrency;
  final String sendDialCode;
  final String receiveDialCode;
  final String sendFlagLabel;
  final String receiveFlagLabel;
  final List<RemitProvider> payerProviders;
  final List<RemitProvider> recipientProviders;
  final String toggleLabel;

  const RemitCorridor({
    required this.sendCountry,
    required this.receiveCountry,
    required this.sendCurrency,
    required this.receiveCurrency,
    required this.sendDialCode,
    required this.receiveDialCode,
    required this.sendFlagLabel,
    required this.receiveFlagLabel,
    required this.payerProviders,
    required this.recipientProviders,
    required this.toggleLabel,
  });
}

const corridorSenCog = RemitCorridor(
  sendCountry: 'SEN',
  receiveCountry: 'COG',
  sendCurrency: 'XOF',
  receiveCurrency: 'XAF',
  sendDialCode: '221',
  receiveDialCode: '242',
  sendFlagLabel: 'Sénégal 🇸🇳',
  receiveFlagLabel: 'Congo 🇨🇬',
  payerProviders: senegalProviders,
  recipientProviders: congoProviders,
  toggleLabel: 'SN → CG',
);

const corridorCogSen = RemitCorridor(
  sendCountry: 'COG',
  receiveCountry: 'SEN',
  sendCurrency: 'XAF',
  receiveCurrency: 'XOF',
  sendDialCode: '242',
  receiveDialCode: '221',
  sendFlagLabel: 'Congo 🇨🇬',
  receiveFlagLabel: 'Sénégal 🇸🇳',
  payerProviders: congoProviders,
  recipientProviders: senegalProviders,
  toggleLabel: 'CG → SN',
);

const kCorridors = <RemitCorridor>[corridorSenCog, corridorCogSen];
