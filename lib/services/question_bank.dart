import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/question.dart';

/// 题库：内置四年级题库（assets）+ 可选从网络下载更新。
class QuestionBank {
  QuestionBank._(this._questions);

  final List<Question> _questions;

  static const String bundledAssetPath = 'assets/questions/grade4.json';

  /// 加载题库：若 [bankUrl] 不为空则优先尝试网络下载，失败时回退内置题库。
  static Future<QuestionBank> load({String? bankUrl}) async {
    if (bankUrl != null && bankUrl.isNotEmpty) {
      try {
        return await loadFromNetwork(bankUrl);
      } catch (_) {
        // 网络下载失败时静默回退到内置题库，保证防沉迷功能始终可用。
      }
    }
    return loadBundled();
  }

  /// 从网络下载题库 JSON。
  static Future<QuestionBank> loadFromNetwork(String url) async {
    final http.Response response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('题库下载失败: HTTP ${response.statusCode}');
    }
    return parse(response.body);
  }

  /// 加载内置题库。
  static Future<QuestionBank> loadBundled() async {
    final String jsonString = await rootBundle.loadString(bundledAssetPath);
    return parse(jsonString);
  }

  /// 解析题库 JSON（校验格式）。
  static QuestionBank parse(String jsonString) {
    final Map<String, dynamic> data =
        json.decode(jsonString) as Map<String, dynamic>;
    final List<dynamic> list = data['questions'] as List<dynamic>;
    final List<Question> questions = list
        .map((dynamic e) => Question.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    if (questions.isEmpty) {
      throw const FormatException('题库为空');
    }
    for (final Question q in questions) {
      if (q.options.isEmpty || q.answerIndex < 0 || q.answerIndex >= q.options.length) {
        throw FormatException('题目数据无效: ${q.id}');
      }
    }
    return QuestionBank._(questions);
  }

  List<Question> get questions => List<Question>.unmodifiable(_questions);

  int get length => _questions.length;

  /// 所有学科列表（语文 / 数学 / 英语）。
  List<String> get subjects =>
      _questions.map((Question q) => q.subject).toSet().toList(growable: false);

  /// 随机抽取 [count] 道题（打乱顺序后取前 count 个）。
  /// [random] 可注入用于确定性测试。
  List<Question> randomQuestions(int count, {Random? random}) {
    if (count <= 0) return <Question>[];
    final Random rng = random ?? Random();
    final List<Question> result = <Question>[];
    while (result.length < count) {
      final List<Question> pool = List<Question>.of(_questions)..shuffle(rng);
      final Set<String> seen = <String>{};
      final List<Question> first = pool
          .where((Question q) => seen.add(q.subject))
          .take(count - result.length).toList();
      result.addAll(first);
      pool.removeWhere(first.contains);
      result.addAll(pool.take(count - result.length));
    }
    return result..shuffle(rng);
  }
}
