/// Lightweight Ethiopian-calendar formatting for payment timestamps.
///
/// Conversion is deterministic and dependency-free so the payment UI does not
/// need a new package. Input [DateTime] values are expected in device-local time.
class EthiopianDateFormatter {
  static const List<String> _monthsAm = <String>[
    'መስከረም', 'ጥቅምት', 'ኅዳር', 'ታኅሣሥ', 'ጥር', 'የካቲት',
    'መጋቢት', 'ሚያዝያ', 'ግንቦት', 'ሰኔ', 'ሐምሌ', 'ነሐሴ', 'ጳጉሜን',
  ];

  static const List<String> _monthsEn = <String>[
    'Meskerem', 'Tikimt', 'Hidar', 'Tahsas', 'Tir', 'Yekatit',
    'Megabit', 'Miazia', 'Ginbot', 'Sene', 'Hamle', 'Nehase', 'Pagumen',
  ];

  static String compact(DateTime value, {required bool isAmharic}) {
    final date = _fromGregorian(value);
    final month = (isAmharic ? _monthsAm : _monthsEn)[date.month - 1];
    return '$month ${date.day}';
  }

  static String full(DateTime value, {required bool isAmharic}) {
    final date = _fromGregorian(value);
    final month = (isAmharic ? _monthsAm : _monthsEn)[date.month - 1];
    return isAmharic
        ? '$month ${date.day}፣ ${date.year} ዓ.ም.'
        : '$month ${date.day}, ${date.year} E.C.';
  }

  static _EthiopianDate _fromGregorian(DateTime value) {
    final int a = (14 - value.month) ~/ 12;
    final int y = value.year + 4800 - a;
    final int m = value.month + (12 * a) - 3;
    final int jdn = value.day +
        ((153 * m + 2) ~/ 5) +
        (365 * y) +
        (y ~/ 4) -
        (y ~/ 100) +
        (y ~/ 400) -
        32045;

    final int r = (jdn - 1723856) % 1461;
    final int n = (r % 365) + (365 * (r ~/ 1460));
    final int year =
        (4 * ((jdn - 1723856) ~/ 1461)) + (r ~/ 365) - (r ~/ 1460);
    return _EthiopianDate(year, (n ~/ 30) + 1, (n % 30) + 1);
  }
}

class _EthiopianDate {
  final int year;
  final int month;
  final int day;

  const _EthiopianDate(this.year, this.month, this.day);
}
