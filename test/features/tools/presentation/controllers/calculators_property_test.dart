import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/features/tools/presentation/controllers/area_converter_controller.dart';
import 'package:ghar360/features/tools/presentation/controllers/capital_gains_controller.dart';
import 'package:ghar360/features/tools/presentation/controllers/carpet_area_controller.dart';
import 'package:ghar360/features/tools/presentation/controllers/emi_calculator_controller.dart';
import 'package:ghar360/features/tools/presentation/controllers/loan_eligibility_controller.dart';

import '../../../../helpers/seeded_cases.dart';

double _amount(Random random) => pow(10, 3 + random.nextDouble() * 7).toDouble();

void main() {
  late ProviderContainer container;
  setUp(() {
    container = ProviderContainer();
    container.listen(emiCalculatorProvider, (_, _) {});
    container.listen(loanEligibilityProvider, (_, _) {});
    container.listen(capitalGainsProvider, (_, _) {});
    container.listen(areaConverterProvider, (_, _) {});
    container.listen(carpetAreaProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  test('an EMI pays the loan off in the given months and never less than the principal', () async {
    final controller = container.read(emiCalculatorProvider.notifier);
    await forSeededCases((random) async {
      final principal = _amount(random);
      // From a rate so small that the closed formula cancels out, up to 100 percent.
      final rate = pow(10, random.nextDouble() * 20 - 18).toDouble();
      final years = 1 + random.nextInt(50);
      controller.updateInputs(principal: '$principal', rate: '$rate', tenure: '$years');
      controller.setTenureInYears(true);
      controller.calculate();
      final byYears = container.read(emiCalculatorProvider).result!;
      controller.setTenureInYears(false);
      controller.updateInputs(tenure: '${years * 12}');
      controller.calculate();
      final result = container.read(emiCalculatorProvider).result!;
      final reason = 'principal=$principal rate=$rate years=$years';
      expect(byYears.monthlyEmi, result.monthlyEmi, reason: reason);
      expect(result.totalInterest, greaterThanOrEqualTo(0), reason: reason);
      expect(result.totalPayment, closeTo(principal + result.totalInterest, principal * 1e-9));
      // Pay it month by month: the present value of the payments is the principal.
      var value = 0.0, discount = 1.0;
      for (var month = 0; month < years * 12; month++) {
        discount /= 1 + rate / 1200;
        value += result.monthlyEmi * discount;
      }
      expect(value, closeTo(principal, principal * 1e-9), reason: reason);
    }, count: 300);
  });

  test('a better applicant or a cheaper loan is never offered less', () async {
    final controller = container.read(loanEligibilityProvider.notifier);
    double offer({
      required double income,
      required double existing,
      required double score,
      required double rate,
      required int age,
    }) {
      controller.updateInputs(income: '$income', existingEmi: '$existing', age: '$age');
      controller.setCreditScore(score);
      controller.setInterestRate(rate);
      controller.calculate();
      final result = container.read(loanEligibilityProvider).result!;
      expect(result.maxLoanAmount, greaterThanOrEqualTo(0));
      expect(result.eligibleEmi, lessThanOrEqualTo(income * .5));
      return result.maxLoanAmount;
    }

    await forSeededCases((random) async {
      final income = _amount(random), existing = random.nextDouble() * income;
      final score = 300 + random.nextInt(601).toDouble();
      final rate = 1 + random.nextDouble() * 24;
      final age = 18 + random.nextInt(63);
      final base = offer(income: income, existing: existing, score: score, rate: rate, age: age);
      final reason = 'income=$income existing=$existing score=$score rate=$rate age=$age';
      for (final better in [
        offer(income: income * 1.1, existing: existing, score: score, rate: rate, age: age),
        offer(income: income, existing: existing / 2, score: score, rate: rate, age: age),
        offer(
          income: income,
          existing: existing,
          score: min(900, score + 60),
          rate: rate,
          age: age,
        ),
        offer(income: income, existing: existing, score: score, rate: rate / 2, age: age),
        offer(income: income, existing: existing, score: score, rate: rate, age: max(18, age - 9)),
      ]) {
        expect(better, greaterThanOrEqualTo(base), reason: reason);
      }
    }, count: 300);
  });

  test('every month of the index table has an index and the index never falls', () {
    // Exhaustive over the months the date picker can offer for the published years.
    final years = CapitalGainsController.ciiValues.keys;
    var previous = 0;
    for (
      var month = CapitalGainsController.firstSelectableDate;
      month.isBefore(DateTime(years.last + 1, 4));
      month = DateTime(month.year, month.month + 1)
    ) {
      final index = CapitalGainsController.ciiValues[CapitalGainsController.financialYear(month)];
      expect(index, greaterThanOrEqualTo(previous), reason: '$month');
      previous = index!;
    }
  });

  test(
    'capital gains tax is never negative, above its rate, or lower for a higher price',
    () async {
      final controller = container.read(capitalGainsProvider.notifier);
      final first = CapitalGainsController.firstSelectableDate;
      final days = DateTime(2026, 12).difference(first).inDays;
      await forSeededCases((random) async {
        final bought = random.nextInt(days), held = random.nextInt(days - bought);
        final purchase = _amount(random), sale = _amount(random);
        final improvement = random.nextBool() ? 0.0 : _amount(random);
        controller.setPurchaseDate(DateTime(first.year, first.month, first.day + bought));
        controller.setSaleDate(DateTime(first.year, first.month, first.day + bought + held));
        CapitalGainsResult tax(double price) {
          controller.updateInputs(
            purchasePrice: '$purchase',
            salePrice: '$price',
            improvementCost: '$improvement',
          );
          controller.calculate();
          return container.read(capitalGainsProvider).result!;
        }

        final result = tax(sale), higher = tax(sale * 1.2);
        final reason = 'bought=$bought held=$held $purchase+$improvement -> $sale';
        final flatGain = max(0, sale - purchase - improvement);
        expect(result.indexedCost, greaterThanOrEqualTo((purchase + improvement) * (1 - 1e-12)));
        expect(result.capitalGain, inInclusiveRange(0, sale), reason: reason);
        expect(result.taxWithIndexation, inInclusiveRange(0, result.capitalGain * .3));
        expect(result.taxWithoutIndexation, inInclusiveRange(0, flatGain * .3 * (1 + 1e-12)));
        expect(higher.taxWithIndexation, greaterThanOrEqualTo(result.taxWithIndexation));
        expect(higher.taxWithoutIndexation, greaterThanOrEqualTo(result.taxWithoutIndexation));
      }, count: 1000);
    },
  );

  test('an area converted to any unit and back is the same area', () async {
    final controller = container.read(areaConverterProvider.notifier);
    await forSeededCases((random) async {
      final area = _amount(random) / 1000;
      for (final from in AreaUnit.values) {
        controller.onUnitChanged(from);
        controller.convert('$area');
        final converted = container.read(areaConverterProvider).conversions;
        expect(converted.keys, AreaUnit.values);
        for (final to in AreaUnit.values) {
          controller.onUnitChanged(to);
          controller.convert('${converted[to]}');
          final back = container.read(areaConverterProvider).conversions[from]!;
          expect(back, closeTo(area, area * 1e-12), reason: '$area $from -> $to');
        }
      }
    });
  });

  test(
    'carpet area is inside the built-up area, which is inside the super built-up area',
    () async {
      final controller = container.read(carpetAreaProvider.notifier);
      await forSeededCases((random) async {
        final area = _amount(random), loading = random.nextInt(101).toDouble();
        controller.updateInputs(superBuiltUp: '$area');
        controller.onLoadingChanged(loading);
        controller.calculate();
        final result = container.read(carpetAreaProvider).result!;
        expect(result.builtUpArea, lessThanOrEqualTo(area));
        expect(result.carpetArea, lessThan(result.builtUpArea));
        expect(result.usablePercentage, inInclusiveRange(44 - 1e-9, 88 + 1e-9), reason: '$loading');
      });
    },
  );
}
