import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiaomi_tv/models/question.dart';
import 'package:xiaomi_tv/services/anti_addiction_controller.dart';
import 'package:xiaomi_tv/services/question_bank.dart';
import 'package:xiaomi_tv/widgets/quiz_overlay.dart';

/// 构造测试题库：所有题的正确答案都在下标 1，
/// 这样测试可以稳定地区分“全对”和“有错”两种情况。
QuestionBank buildTestBank() {
  return QuestionBank.parse('''
{
  "grade": 4,
  "version": "test",
  "questions": [
    {"id": "t1", "subject": "数学", "question": "1+1=?", "options": ["a0", "a1", "a2", "a3"], "answerIndex": 1},
    {"id": "t2", "subject": "数学", "question": "2+2=?", "options": ["b0", "b1", "b2", "b3"], "answerIndex": 1},
    {"id": "t3", "subject": "语文", "question": "“春晓”的作者?", "options": ["c0", "c1", "c2", "c3"], "answerIndex": 1},
    {"id": "t4", "subject": "英语", "question": "“苹果”英文?", "options": ["d0", "d1", "d2", "d3"], "answerIndex": 1},
    {"id": "t5", "subject": "数学", "question": "5*6=?", "options": ["e0", "e1", "e2", "e3"], "answerIndex": 1},
    {"id": "t6", "subject": "语文", "question": "拼音“shang”对应?", "options": ["f0", "f1", "f2", "f3"], "answerIndex": 1},
    {"id": "t7", "subject": "英语", "question": "“狗”英文?", "options": ["g0", "g1", "g2", "g3"], "answerIndex": 1},
    {"id": "t8", "subject": "数学", "question": "10-3=?", "options": ["h0", "h1", "h2", "h3"], "answerIndex": 1},
    {"id": "t9", "subject": "语文", "question": "“百花齐放”中“齐”意思?", "options": ["i0", "i1", "i2", "i3"], "answerIndex": 1},
    {"id": "t10", "subject": "英语", "question": "“七”英文?", "options": ["j0", "j1", "j2", "j3"], "answerIndex": 1},
    {"id": "t11", "subject": "数学", "question": "3*4=?", "options": ["k0", "k1", "k2", "k3"], "answerIndex": 1},
    {"id": "t12", "subject": "语文", "question": "“孤帆一片日边来”上一句?", "options": ["l0", "l1", "l2", "l3"], "answerIndex": 1}
  ]
}
''');
}

/// 包装页：点击按钮弹出答题窗口，并记录结果。
class TestHarness extends StatefulWidget {
  const TestHarness({super.key, required this.controller, required this.bank});

  final AntiAddictionController controller;
  final QuestionBank bank;

  @override
  State<TestHarness> createState() => TestHarnessState();
}

class TestHarnessState extends State<TestHarness> {
  bool? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            widget.controller.startQuiz();
            result = await QuizOverlay.show(
              context,
              controller: widget.controller,
              questionBank: widget.bank,
            );
          },
          child: const Text('showQuiz'),
        ),
      ),
    );
  }
}

/// 读取当前弹窗展示的题目（ListView 懒加载，只渲染可见部分，
/// 因此通过 state 获取完整题目列表）。
List<Question> shownQuestions(WidgetTester tester) {
  final dynamic state = tester.state(find.byType(QuizOverlay));
  return (state.currentQuestions as List<Question>);
}

/// 点击某道题的指定选项文字。
Future<void> tapOption(WidgetTester tester, Question q, int optionIndex) async {
  final String text = q.options[optionIndex];
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pump();
}

/// 答对（或故意答错）弹窗中全部题目。
Future<void> answerAll(WidgetTester tester, {required bool allCorrect}) async {
  final List<Question> questions = shownQuestions(tester);
  for (final Question q in questions) {
    final int index =
        allCorrect ? q.answerIndex : (q.answerIndex + 1) % q.options.length;
    await tapOption(tester, q, index);
  }
}

/// 部分题目答错：第一题答错，其余答对。
Future<void> answerFirstWrong(WidgetTester tester) async {
  final List<Question> questions = shownQuestions(tester);
  await tapOption(tester, questions.first,
      (questions.first.answerIndex + 1) % questions.first.options.length);
  for (final Question q in questions.sublist(1)) {
    await tapOption(tester, q, q.answerIndex);
  }
}

Future<void> submit(WidgetTester tester) async {
  await tester.ensureVisible(find.text('提交答案'));
  await tester.tap(find.text('提交答案'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('首次弹 3 道题，未全对自动弹 4 道，全对才关闭',
      (WidgetTester tester) async {
    final AntiAddictionController controller = AntiAddictionController();
    final QuestionBank bank = buildTestBank();

    await tester.pumpWidget(MaterialApp(
      home: TestHarness(controller: controller, bank: bank),
    ));

    await tester.tap(find.text('showQuiz'));
    await tester.pumpAndSettle();

    // 第一次弹出 3 道题。
    expect(find.textContaining('答对 3 道题'), findsOneWidget);
    expect(find.textContaining('第 1 次'), findsOneWidget);
    expect(shownQuestions(tester).length, 3);

    // 第一题故意答错，其余答对 → 提交不通过。
    await answerFirstWrong(tester);
    await submit(tester);

    // 弹窗未关闭，自动重新生成 4 道题。
    expect(find.textContaining('答对 4 道题'), findsOneWidget);
    expect(find.textContaining('第 2 次'), findsOneWidget);
    expect(shownQuestions(tester).length, 4);
    expect(find.textContaining('没有全部答对'), findsWidgets);

    // 全部答对 → 关闭弹窗。
    await answerAll(tester, allCorrect: true);
    await submit(tester);

    expect(find.byType(QuizOverlay), findsNothing);
    expect(controller.quizActive, isFalse);
    expect(controller.attempt, 1);
    expect(controller.accumulated, Duration.zero);
  });

  testWidgets('未作答完所有题目时提交会被拦截', (WidgetTester tester) async {
    final AntiAddictionController controller = AntiAddictionController();
    final QuestionBank bank = buildTestBank();

    await tester.pumpWidget(MaterialApp(
      home: TestHarness(controller: controller, bank: bank),
    ));

    await tester.tap(find.text('showQuiz'));
    await tester.pumpAndSettle();

    // 只答第一题，其余留空。
    final List<Question> questions = shownQuestions(tester);
    await tapOption(tester, questions.first, questions.first.answerIndex);
    await submit(tester);

    expect(find.textContaining('还有题目没有作答'), findsOneWidget);
    expect(controller.attempt, 1);
    expect(find.byType(QuizOverlay), findsOneWidget);
  });

  testWidgets('弹窗不可通过点击外部关闭', (WidgetTester tester) async {
    final AntiAddictionController controller = AntiAddictionController();
    final QuestionBank bank = buildTestBank();

    await tester.pumpWidget(MaterialApp(
      home: TestHarness(controller: controller, bank: bank),
    ));

    await tester.tap(find.text('showQuiz'));
    await tester.pumpAndSettle();

    // 点击对话框外的遮罩区域。
    await tester.tapAt(const Offset(8, 8));
    await tester.pump();

    expect(find.byType(QuizOverlay), findsOneWidget);
    expect(shownQuestions(tester).length, 3);
    expect(controller.quizActive, isTrue);
  });

  testWidgets('连续失败时题数按 3、4、5 递增', (WidgetTester tester) async {
    final AntiAddictionController controller = AntiAddictionController();
    final QuestionBank bank = buildTestBank();

    await tester.pumpWidget(MaterialApp(
      home: TestHarness(controller: controller, bank: bank),
    ));

    await tester.tap(find.text('showQuiz'));
    await tester.pumpAndSettle();

    // 第 1 次：3 道题全部答错。
    expect(shownQuestions(tester).length, 3);
    await answerAll(tester, allCorrect: false);
    await submit(tester);
    expect(controller.questionCount, 4);
    expect(shownQuestions(tester).length, 4);

    // 第 2 次：4 道题全部答错。
    await answerAll(tester, allCorrect: false);
    await submit(tester);
    expect(controller.questionCount, 5);
    expect(shownQuestions(tester).length, 5);

    // 第 3 次：5 道题全部答对 → 关闭。
    await answerAll(tester, allCorrect: true);
    await submit(tester);
    expect(controller.quizActive, isFalse);
    expect(find.byType(QuizOverlay), findsNothing);
  });
}
