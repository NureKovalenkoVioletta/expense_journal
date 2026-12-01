/// Кількість витрат у змодельованому великому журналі
const int simulatedExpenseCount = 500000000;

/// Кількість різних сум у копійках, які повторюються в змодельованому журналі
const int simulatedAmountVariants = 100000;

/// Кількість копійок в одній гривні
const int kopecksPerHryvnia = 100;

/// Обчислює загальну суму в гривнях змодельованого журналу з [count] витрат
double simulatedTotalUah(int count) {
  var totalKopecks = 0;
  for (var index = 0; index < count; index++) {
    totalKopecks += index % simulatedAmountVariants;
  }
  return totalKopecks / kopecksPerHryvnia;
}
