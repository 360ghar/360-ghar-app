/// Present value of one rupee paid at the end of each month.
///
/// Both calculators bound the term at 600 months. Discounting backwards
/// avoids the cancellation in (1 + r)^n - 1 when the rate is tiny.
double annuityFactor(double annualPercent, int months) {
  final growth = 1 + annualPercent / 1200;
  var value = 0.0;
  for (var i = 0; i < months; i++) {
    value = (value + 1) / growth;
  }
  return value;
}
