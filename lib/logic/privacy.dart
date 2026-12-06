/// AI로 보내기 전에 OCR 텍스트에서 개인식별정보를 지운다. (폰 안에서 실행)
class Privacy {
  static const _d = r'[-–—‐−]'; // OCR이 하이픈을 다른 대시로 읽는 경우까지 포함

  // 주민·외국인등록번호. 공백만으로는 잇지 않는다 (쉼표 없는 금액 두 칸을 오인하지 않도록)
  static final _rrn =
      RegExp(r'(?<!\d)\d{6}(?:\s*' + _d + r'\s*)?[1-8][\d*xX●•]{6}(?!\d)');
  static final _bizNo =
      RegExp(r'(?<!\d)\d{3}' + _d + r'\d{2}' + _d + r'\d{5}(?!\d)'); // 사업자등록번호
  static final _mobile = RegExp(
      r'(?<!\d)(?:\+?82[\s-]*0?|0)1[016789][\s.\-–—]*\d{3,4}[\s.\-–—]*\d{4}(?!\d)');
  static final _landline =
      RegExp(r'(?<!\d)0\d{1,2}\s*[-–—.)]\s*\d{3,4}\s*[-–—.]\s*\d{4}(?!\d)');
  static final _account = RegExp(r'(?<!\d)\d{2,6}' +
      _d +
      r'\d{2,6}' +
      _d +
      r'\d{2,8}(?:' +
      _d +
      r'\d{1,6})?(?!\d)');
  static final _longDigits =
      RegExp(r'(?<![\d,.])\d{10,16}(?![\d,])'); // 임금일 수 없는 긴 숫자
  static final _labeledAccount =
      RegExp(r'(계\s*좌(?:\s*번\s*호)?)([^\n\d]{0,16})(\d[\d\-–—]{6,}\d)');
  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+');

  // 이름 칸: "성명: 홍길동", "근로자: 홍길동", "근로자 홍길동", "김사장 (인)"
  static final _nameLabel =
      RegExp(r'(성\s*명|이\s*름)\s*[:：]?\s*([가-힣]{2,4})(?![가-힣])');
  static final _nameRole = RegExp(
      r'(근\s*로\s*자|사\s*업\s*주|대\s*표\s*이\s*사|대\s*표\s*자?)\s*[:：]\s*([가-힣]{2,4})(?![가-힣])');
  static final _nameRoleLoose = RegExp(
      r'(근\s*로\s*자|사\s*업\s*주|대\s*표\s*이\s*사|대\s*표\s*자)\s+([가-힣]{3})(?![가-힣])');
  static final _nameSign = RegExp(r'([가-힣]{2,4})\s*\((인|서명)\)');

  // "주 소정근로시간"을 주소로 오인하지 않도록 "소정"은 제외한다
  static final _address =
      RegExp(r'(?<![가-힣])(주\s*소(?!\s*정)|소\s*재\s*지)\s*[:：]?\s*[^\n]+');
  static final _roadAddress = RegExp(
      r'[가-힣]+(?:특별시|광역시|특별자치시|도|시)\s+[가-힣]+(?:구|군|시)\s+[가-힣0-9]+(?:로|길)(?:\s*\d+(?:-\d+)?)?');

  /// 이름 자리에 올 수 있지만 이름이 아닌 문서 용어
  static const _notNames = {
    '지급일',
    '사업장',
    '근로일',
    '근로일수',
    '귀속연월',
    '총근로',
    '연락처',
    '전화',
    '주소',
    '서명',
    '명의',
    '부담',
    '부담금',
    '대표',
    '대표자',
    '에게',
    '기본급',
    '근로자',
    '사업주',
    '사용자',
    '본인',
    '명세서',
    '계약서',
    '동의',
    '확인',
    '날짜',
    '일자',
  };

  static const _workplaceLabels = [
    r'사\s*업\s*체\s*명',
    r'상\s*호(?:\s*명)?',
    r'회\s*사\s*명',
    r'사\s*업\s*장\s*명',
    r'사\s*업\s*장',
    r'근\s*무\s*(?:장\s*소|지)',
  ];
  static final _workplaceIntro =
      RegExp(r'(?:^|\n)\s*([^\n("“]{2,30}?)\s*\(\s*이하\s*["“”]?\s*(?:사업주|갑|회사)');
  static final _workplaceCut =
      RegExp(r'\s{2,}|\s*(?:전화|연락처|대표|주소|사업자|TEL|Tel)');
  static final _notWorkplace =
      RegExp(r'에서|한다|합니다|에게|하여|따라|특별시|광역시|^소재지|^주소|[.:：]');

  /// [masked] 지운 결과, [count] 지운 개수
  static ({String masked, int count}) mask(String text) {
    final r = maskDocuments(text, '');
    return (masked: r.contract, count: r.count);
  }

  /// 두 문서를 함께 지운다. 한 문서에서 찾은 이름·사업장명은 다른 문서에서도 지운다.
  /// [workplace]는 폰 안에서 찾은 사업장명으로, 화면 표시용이며 AI로 보내지 않는다.
  static ({String contract, String payslip, int count, String? workplace})
      maskDocuments(String contract, String payslip) {
    final places = [..._findWorkplaces(contract), ..._findWorkplaces(payslip)];
    final names = <String>{};
    var count = 0;

    String sub(String s, RegExp re, String? Function(Match) f) =>
        s.replaceAllMapped(re, (m) {
          final v = f(m);
          if (v == null) return m.group(0)!;
          count++;
          return v;
        });

    String? name(Match m, String out) {
      final n = m.group(2)!;
      if (_notNames.contains(n)) return null;
      names.add(n);
      return out;
    }

    String maskIds(String text) {
      var s = text;
      s = sub(s, _rrn, (_) => '[주민번호]');
      s = sub(s, _bizNo, (_) => '[사업자번호]');
      s = sub(s, _mobile, (_) => '[전화번호]');
      s = sub(s, _landline, (_) => '[전화번호]');
      s = sub(
          s,
          _account,
          (m) => m.group(0)!.replaceAll(RegExp(r'\D'), '').length >= 10
              ? '[계좌번호]'
              : null);
      s = sub(s, _labeledAccount, (m) => '${m.group(1)}${m.group(2)}[계좌번호]');
      s = sub(s, _longDigits, (_) => '[계좌번호]');
      s = sub(s, _email, (_) => '[이메일]');
      s = sub(s, _address, (m) => '${m.group(1)}: [주소]');
      s = sub(s, _roadAddress, (_) => '[주소]');
      s = sub(s, _nameLabel, (m) => name(m, '${m.group(1)}: [이름]'));
      s = sub(s, _nameRole, (m) => name(m, '${m.group(1)}: [이름]'));
      // 콜론 없는 형태는 근거가 약하므로 이 자리만 지우고 문서 전체로 퍼뜨리지 않는다
      s = sub(s, _nameRoleLoose,
          (m) => _notNames.contains(m.group(2)) ? null : '${m.group(1)}: [이름]');
      s = sub(s, _nameSign, (m) {
        final n = m.group(1)!;
        if (_notNames.contains(n)) return null;
        names.add(n);
        return '[이름] (${m.group(2)})';
      });
      return s;
    }

    String maskKnown(String text) {
      var s = text;
      for (final re in _placePatterns(places)) {
        s = sub(s, re, (_) => '[사업장]');
      }
      for (final n in names.where((n) => n.length >= 3)) {
        s = sub(s, RegExp(RegExp.escape(n)), (_) => '[이름]');
      }
      return s;
    }

    final c = maskIds(contract);
    final p = maskIds(payslip);
    return (
      contract: maskKnown(c),
      payslip: maskKnown(p),
      count: count,
      workplace: places.isEmpty ? null : places.first,
    );
  }

  /// 라벨 우선순위대로 사업장명 후보를 찾는다
  static List<String> _findWorkplaces(String text) {
    final out = <String>[];
    void add(String raw) {
      final v = raw
          .split(_workplaceCut)
          .first
          .replaceFirst(RegExp(r'\s*\(이하.*$'), '')
          .trim();
      if (v.length < 2 ||
          v.length > 30 ||
          _notWorkplace.hasMatch(v) ||
          _notNames.contains(v)) {
        return;
      }
      if (!out.contains(v)) out.add(v);
    }

    for (final l in _workplaceLabels) {
      final re = RegExp('(?<![가-힣])(?:$l)(?:\\s*[:：]\\s*|\\s+)([^\\n]+)');
      for (final m in re.allMatches(text)) {
        add(m.group(1)!);
      }
    }
    for (final m in _workplaceIntro.allMatches(text)) {
      add(m.group(1)!);
    }
    return out;
  }

  /// 사업장명 전체와 3글자 이상 단어를, 줄바꿈·공백이 끼어도 찾도록 만든다 (긴 것부터)
  static List<RegExp> _placePatterns(List<String> places) {
    const generic = {'주식회사', '유한회사'};
    final terms = <String>{};
    for (final p in places) {
      terms.add(p.replaceAll(RegExp(r'\s+'), ''));
      for (final t in p.split(RegExp(r'\s+'))) {
        if (t.length >= 3 && !generic.contains(t)) terms.add(t);
      }
    }
    final sorted = terms.toList()..sort((a, b) => b.length.compareTo(a.length));
    return [
      for (final t in sorted)
        RegExp(t.split('').map(RegExp.escape).join(r'\s*'))
    ];
  }
}
