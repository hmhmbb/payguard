/// 연도별 법정 기준값.
/// 출처: 최저임금위원회 고시(2024~2027), 2026년 4대보험 요율(국민연금 9.5%·건강보험 7.19%·
/// 장기요양 건강보험료의 13.14%·고용보험 1.8%, 각각 근로자는 절반 부담).
class LaborRules {
  const LaborRules({
    required this.year,
    required this.minWage,
    required this.pension,
    required this.health,
    required this.ltcOfHealth,
    required this.employment,
  });

  final int year;
  final int minWage; // 시간당 최저임금 (원)
  final double pension; // 국민연금 근로자 부담률
  final double health; // 건강보험 근로자 부담률
  final double ltcOfHealth; // 장기요양보험료 = 건강보험료 × 이 비율
  final double employment; // 고용보험(실업급여) 근로자 부담률

  static const Map<int, LaborRules> _table = {
    2024: LaborRules(
        year: 2024,
        minWage: 9860,
        pension: 0.045,
        health: 0.03545,
        ltcOfHealth: 0.1295,
        employment: 0.009),
    2025: LaborRules(
        year: 2025,
        minWage: 10030,
        pension: 0.045,
        health: 0.03545,
        ltcOfHealth: 0.1295,
        employment: 0.009),
    2026: LaborRules(
        year: 2026,
        minWage: 10320,
        pension: 0.0475,
        health: 0.03595,
        ltcOfHealth: 0.1314,
        employment: 0.009),
    2027: LaborRules(
        year: 2027,
        minWage: 10700,
        pension: 0.0475,
        health: 0.03595,
        ltcOfHealth: 0.1314,
        employment: 0.009),
  };

  /// 표에 없는 연도는 가장 가까운 연도 기준을 쓴다.
  static LaborRules of(int year) {
    if (_table.containsKey(year)) return _table[year]!;
    final years = _table.keys.toList()..sort();
    return year < years.first ? _table[years.first]! : _table[years.last]!;
  }

  static bool has(int year) => _table.containsKey(year);
  static List<int> get years => _table.keys.toList()..sort();

  /// 주휴수당 대상 기준: 1주 소정근로시간 15시간 이상
  static const int holidayMinWeeklyHours = 15;

  /// 국민연금·건강보험·고용보험 가입 대상 기준(일반적): 월 60시간 이상
  static const int insuranceMinMonthlyHours = 60;

  /// 3.3% 원천징수 (사업소득세 3% + 지방소득세 0.3%)
  static const double bizTaxRate = 0.033;
}
