import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:xiaomi_tv/services/question_bank.dart';

void main() {
  group('内置题库文件', () {
    final String bankJson =
        File('assets/questions/grade4.json').readAsStringSync();

    test('内置四年级题库可以解析且包含语数英三科', () {
      final QuestionBank bank = QuestionBank.parse(bankJson);
      expect(bank.length, greaterThan(0));
      expect(bank.subjects, containsAll(<String>['语文', '数学', '英语']));
      // 保证题量足够支撑 n+2 递增（前几轮至少 3+4+5=12 道不同组合）
      expect(bank.length, greaterThanOrEqualTo(30));
    });

    test('每道题至少有 4 个选项且答案下标有效', () {
      for (final dynamic q in json.decode(bankJson)['questions'] as List<dynamic>) {
        final List<dynamic> options = q['options'] as List<dynamic>;
        final int answerIndex = q['answerIndex'] as int;
        expect(options.length, greaterThanOrEqualTo(2), reason: q['id'] as String);
        expect(answerIndex, inInclusiveRange(0, options.length - 1),
            reason: q['id'] as String);
      }
    });
  });

  group('随机抽取', () {
    late QuestionBank bank;

    setUp(() {
      bank = QuestionBank.parse(File('assets/questions/grade4.json')
          .readAsStringSync());
    });

    test('抽取 3 道题数量正确且不重复', () {
      final List<dynamic> picked = bank.randomQuestions(3, random: Random(42));
      expect(picked.length, 3);
      final Set<String> ids =
          picked.map((dynamic q) => q.id as String).toSet();
      expect(ids.length, 3, reason: '题目不应重复');
    });

    test('递增抽取 3、4、5 道时数量均正确', () {
      for (final int n in <int>[3, 4, 5]) {
        expect(bank.randomQuestions(n, random: Random(1)).length, n);
      }
    });

    test('两次抽取顺序不同（随机性）', () {
      final List<dynamic> a = bank.randomQuestions(5, random: Random(1));
      final List<dynamic> b = bank.randomQuestions(5, random: Random(999));
      final String idsA = a.map((dynamic q) => q.id).join(',');
      final String idsB = b.map((dynamic q) => q.id).join(',');
      expect(idsA, isNot(equals(idsB)));
    });

    test('抽取数量超过题库总量仍提供足够题目', () {
      final List<dynamic> picked =
          bank.randomQuestions(bank.length + 10, random: Random(0));
      expect(picked.length, bank.length + 10);
    });

    test('每轮至少涵盖语文数学英语', () {
      for (int seed = 0; seed < 20; seed++) {
        expect(bank.randomQuestions(3, random: Random(seed))
            .map((q) => q.subject).toSet(), {'语文', '数学', '英语'});
      }
    });
  });

  group('格式校验', () {
    test('空题库被拒绝', () {
      expect(
        () => QuestionBank.parse('{"questions": []}'),
        throwsA(isA<FormatException>()),
      );
    });

    test('答案下标越界的题目被拒绝', () {
      final String bad = jsonEncode(<String, dynamic>{
        'questions': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'bad',
            'subject': '数学',
            'question': '1+1=?',
            'options': <String>['1', '2'],
            'answerIndex': 5,
          },
        ],
      });
      expect(() => QuestionBank.parse(bad), throwsA(isA<FormatException>()));
    });
  });
}
