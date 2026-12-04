import 'package:flutter_test/flutter_test.dart';
import 'package:xiaomi_tv/models/question.dart';
import 'package:xiaomi_tv/services/anti_addiction_controller.dart';

Question q(String id, int answerIndex) => Question(
      id: id,
      subject: '数学',
      question: 'q$id',
      options: const <String>['A', 'B', 'C', 'D'],
      answerIndex: answerIndex,
    );

List<Question> gen(int n) =>
    List<Question>.generate(n, (int i) => q('q$i', i % 4));

void main() {
  group('观看计时触发', () {
    test('默认阈值 30 分钟，累计达到后触发弹题', () {
      final AntiAddictionController c = AntiAddictionController();
      expect(c.enabled, isTrue);
      expect(c.thresholdMinutes, 30);

      // 累计 29 分钟 59 秒：不触发
      expect(c.tick(const Duration(minutes: 29)), isFalse);
      expect(c.tick(const Duration(seconds: 59)), isFalse);

      // 再累计 1 秒达到 30 分钟：触发
      expect(c.tick(const Duration(seconds: 1)), isTrue);
      expect(c.accumulated, const Duration(minutes: 30));
    });

    test('自定义阈值时间生效', () {
      final AntiAddictionController c =
          AntiAddictionController(thresholdMinutes: 10);
      expect(c.tick(const Duration(minutes: 9)), isFalse);
      expect(c.tick(const Duration(minutes: 1)), isTrue);
    });

    test('开关关闭时不累计不触发', () {
      final AntiAddictionController c = AntiAddictionController(enabled: false);
      expect(c.tick(const Duration(minutes: 31)), isFalse);
      expect(c.accumulated, Duration.zero);
    });

    test('弹题期间暂停计时', () {
      final AntiAddictionController c =
          AntiAddictionController(thresholdMinutes: 30);
      c.startQuiz();
      expect(c.quizActive, isTrue);
      expect(c.tick(const Duration(minutes: 60)), isFalse);
      expect(c.accumulated, Duration.zero);
    });

    test('答对后计时清零重新开始', () {
      final AntiAddictionController c =
          AntiAddictionController(thresholdMinutes: 30);
      expect(c.tick(const Duration(minutes: 30)), isTrue);
      c.startQuiz();
      final List<Question> questions = gen(3);
      final bool passed = c.submitAnswers(
        questions,
        questions.map((Question q) => q.answerIndex).toList(),
      );
      expect(passed, isTrue);
      expect(c.accumulated, Duration.zero);
      // 新一轮累计仍然正常
      expect(c.tick(const Duration(minutes: 30)), isTrue);
    });
  });

  group('n+2 递增规则', () {
    test('第 1 次弹 3 道题', () {
      final AntiAddictionController c = AntiAddictionController();
      c.startQuiz();
      expect(c.attempt, 1);
      expect(c.questionCount, 3);
    });

    test('第 n 次弹 n+2 道题：3,4,5,6...', () {
      final AntiAddictionController c = AntiAddictionController();
      c.startQuiz();

      for (int n = 1; n <= 5; n++) {
        expect(c.questionCount, n + 2, reason: '第 $n 次应弹 ${n + 2} 道题');
        final List<Question> questions = gen(c.questionCount);
        // 全部答错
        final bool passed = c.submitAnswers(
          questions,
          questions
              .map((Question q) => (q.answerIndex + 1) % 4)
              .toList(),
        );
        expect(passed, isFalse);
      }
    });

    test('全部答对才关闭：前两次失败后第三次全对', () {
      final AntiAddictionController c = AntiAddictionController();
      c.startQuiz();

      // 第 1 次：3 道题，错 1 道 → 不关闭，次数变 2
      List<Question> questions = gen(3);
      List<int> answers = questions
          .map((Question q) => q.answerIndex)
          .toList();
      answers[0] = (answers[0] + 1) % 4;
      expect(c.submitAnswers(questions, answers), isFalse);
      expect(c.attempt, 2);
      expect(c.quizActive, isTrue);

      // 第 2 次：4 道题，错 1 道 → 不关闭，次数变 3
      questions = gen(4);
      answers = questions.map((Question q) => q.answerIndex).toList();
      answers[1] = (answers[1] + 1) % 4;
      expect(c.submitAnswers(questions, answers), isFalse);
      expect(c.attempt, 3);
      expect(c.quizActive, isTrue);

      // 第 3 次：5 道题全对 → 关闭，重置
      questions = gen(5);
      answers = questions.map((Question q) => q.answerIndex).toList();
      expect(c.submitAnswers(questions, answers), isTrue);
      expect(c.quizActive, isFalse);
      expect(c.attempt, 1);
      expect(c.accumulated, Duration.zero);
    });

    test('题目与答案数量不一致抛异常', () {
      final AntiAddictionController c = AntiAddictionController();
      expect(
        () => c.submitAnswers(gen(3), <int>[0, 1]),
        throwsArgumentError,
      );
    });
  });

  group('reset', () {
    test('关闭防沉迷时清空状态不影响其他功能', () {
      final AntiAddictionController c = AntiAddictionController();
      c.tick(const Duration(minutes: 20));
      c.startQuiz();
      c.submitAnswers(gen(3), <int>[3, 3, 3]);
      c.reset();
      expect(c.accumulated, Duration.zero);
      expect(c.attempt, 1);
      expect(c.quizActive, isFalse);
    });
  });
}
