/// Indian cash drawer denominations and exact change calculation.
/// Amounts returned by this class are integer paise to avoid floating-point money.
class CashDenominationResult {
  const CashDenominationResult({
    required this.tenderedMinor,
    required this.amountDueMinor,
    required this.changeMinor,
    required this.shortfallMinor,
    required this.denominations,
  });

  final int tenderedMinor;
  final int amountDueMinor;
  final int changeMinor;
  final int shortfallMinor;
  final Map<int, int> denominations;

  bool get isSufficient => shortfallMinor == 0;
}

class CashDenominationCalculator {
  const CashDenominationCalculator();

  static const supportedRupeeDenominations = <int>[
    500, 200, 100, 50, 20, 10, 5, 2, 1,
  ];

  CashDenominationResult calculate({
    required int amountDueMinor,
    required Map<int, int> noteCounts,
  }) {
    if (amountDueMinor < 0) {
      throw ArgumentError.value(amountDueMinor, 'amountDueMinor', 'Cannot be negative.');
    }
    var tenderedMinor = 0;
    final normalized = <int, int>{};
    for (final entry in noteCounts.entries) {
      if (!supportedRupeeDenominations.contains(entry.key)) {
        throw ArgumentError.value(entry.key, 'denomination', 'Unsupported Indian rupee denomination.');
      }
      if (entry.value < 0) {
        throw ArgumentError.value(entry.value, 'count', 'Note/coin count cannot be negative.');
      }
      normalized[entry.key] = entry.value;
      tenderedMinor += entry.key * 100 * entry.value;
    }
    final difference = tenderedMinor - amountDueMinor;
    return CashDenominationResult(
      tenderedMinor: tenderedMinor,
      amountDueMinor: amountDueMinor,
      changeMinor: difference > 0 ? difference : 0,
      shortfallMinor: difference < 0 ? -difference : 0,
      denominations: Map.unmodifiable(normalized),
    );
  }
}
