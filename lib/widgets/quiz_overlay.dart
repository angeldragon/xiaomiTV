import 'package:flutter/material.dart';

import '../models/question.dart';
import '../services/anti_addiction_controller.dart';
import '../services/question_bank.dart';

/// 防沉迷答题弹窗。
///
/// 通过 [show] 弹出；全部答对后返回 true 并关闭，弹窗不可点击外部关闭。
class QuizOverlay extends StatefulWidget {
  const QuizOverlay({
    super.key,
    required this.controller,
    required this.questionBank,
  });

  final AntiAddictionController controller;
  final QuestionBank questionBank;

  /// 弹出答题窗口。返回 true 表示用户已全部答对并通过。
  static Future<bool> show(
    BuildContext context, {
    required AntiAddictionController controller,
    required QuestionBank questionBank,
  }) async {
    final bool passed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          barrierColor: Colors.black87,
          builder: (BuildContext context) => QuizOverlay(
            controller: controller,
            questionBank: questionBank,
          ),
        ) ??
        false;
    return passed;
  }

  @override
  State<QuizOverlay> createState() => _QuizOverlayState();
}

class _QuizOverlayState extends State<QuizOverlay> {
  late List<Question> _questions;
  late List<int> _selected;
  String? _errorMessage;

  /// 当前展示的题目（ListView 懒加载只渲染可见部分，测试时通过此属性获取完整列表）。
  @visibleForTesting
  List<Question> get currentQuestions => _questions;

  @override
  void initState() {
    super.initState();
    _generateQuestions();
  }

  /// 根据当前第 [AntiAddictionController.attempt] 次生成 n + 2 道题。
  void _generateQuestions() {
    _questions = widget.questionBank
        .randomQuestions(widget.controller.questionCount);
    _selected = List<int>.filled(_questions.length, -1);
    _errorMessage = null;
  }

  bool get _allAnswered => _selected.every((int index) => index >= 0);

  void _submit() {
    if (!_allAnswered) {
      setState(() {
        _errorMessage = '还有题目没有作答，请全部作答后再提交。';
      });
      return;
    }
    final bool passed = widget.controller.submitAnswers(_questions, _selected);
    if (passed) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _generateQuestions();
        _errorMessage =
            '第 ${widget.controller.attempt - 1} 次没有全部答对，再答 ${widget.controller.questionCount} 道题，全对才能继续观看。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double maxHeight = MediaQuery.of(context).size.height * 0.85;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 640, maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
                child: Text(
                  '休息一下吧，答对 ${widget.controller.questionCount} 道题才能继续观看（第 ${widget.controller.attempt} 次）',
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: List<Widget>.generate(
                    _questions.length,
                    _buildQuestionCard,
                  ),
                ),
              ),
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _errorMessage!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.check),
                    label: const Text('提交答案', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionCard(int index) {
    final Question question = _questions[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Chip(
                  label: Text(question.subject),
                  backgroundColor:
                      Theme.of(context).colorScheme.secondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${index + 1}. ${question.question}',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...List<Widget>.generate(question.options.length, (int opt) {
              return RadioListTile<int>(
                title: Text(question.options[opt]),
                value: opt,
                groupValue: _selected[index],
                onChanged: (int? value) {
                  setState(() {
                    _selected[index] = value ?? -1;
                    _errorMessage = null;
                  });
                },
                dense: true,
              );
            }),
          ],
        ),
      ),
    );
  }
}
