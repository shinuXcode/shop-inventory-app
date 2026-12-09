import 'package:flutter_test/flutter_test.dart';
import 'package:sbill/core/billing/cash_denomination_calculator.dart';

void main() {
  const calculator = CashDenominationCalculator();

  test('collects mixed notes and calculates exact change in paise', () {
    final result = calculator.calculate(
      amountDueMinor: 45784,
      noteCounts: const {500: 1},
    );

    expect(result.tenderedMinor, 50000);
    expect(result.changeMinor, 4216);
    expect(result.shortfallMinor, 0);
    expect(result.isSufficient, isTrue);
  });

  test('reports shortfall without producing negative change', () {
    final result = calculator.calculate(
      amountDueMinor: 12500,
      noteCounts: const {100: 1},
    );

    expect(result.changeMinor, 0);
    expect(result.shortfallMinor, 2500);
    expect(result.isSufficient, isFalse);
  });

  test('rejects negative counts and unsupported denominations', () {
    expect(
      () => calculator.calculate(amountDueMinor: 100, noteCounts: const {100: -1}),
      throwsArgumentError,
    );
    expect(
      () => calculator.calculate(amountDueMinor: 100, noteCounts: const {2000: 1}),
      throwsArgumentError,
    );
  });
}
