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

  // Tarification + limites — DOIT rester synchronisé avec public.remittance_corridors.
  // Sert à l'estimation/validation affichée (le devis serveur fait foi).
  final double feePercent;
  final double feeMin;
  final double fxRate;
  final double minAmount;
  final double maxAmount;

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
    required this.feePercent,
    required this.feeMin,
    required this.fxRate,
    required this.minAmount,
    required this.maxAmount,
  });

  /// Frais estimés pour un montant (mêmes règles que le serveur).
  double estimatedFee(double amount) {
    final fee = (feeFixed + amount * feePercent);
    return fee < feeMin ? feeMin : fee;
  }

  // Pas de frais fixe pour l'instant (aligné sur la base).
  double get feeFixed => 0;

  double estimatedReceive(double amount) => amount * fxRate;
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
  feePercent: 0.045,
  feeMin: 100,
  fxRate: 0.99,
  minAmount: 100,
  maxAmount: 1000000,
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
  feePercent: 0.073,
  feeMin: 100,
  fxRate: 0.99,
  minAmount: 100,
  maxAmount: 1000000,
);

const kCorridors = <RemitCorridor>[corridorSenCog, corridorCogSen];
