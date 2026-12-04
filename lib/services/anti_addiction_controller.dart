import '../models/question.dart';

/// 防沉迷核心控制器（纯 Dart，可单元测试）。
///
/// 规则：
/// - 观看时间累计达到阈值（默认 30 分钟）后触发弹题，同时暂停播放。
/// - 第 1 次弹出 3 道题；若未全部答对，第 2 次弹出 4 道；
///   第 n 次弹出 n + 2 道题，直至某次全部答对才关闭弹窗。
/// - 关闭后观看计时清零，重新开始累计。
class AntiAddictionController {
  AntiAddictionController({
    this.enabled = true,
    this.thresholdMinutes = 30,
  });

  /// 防沉迷开关，默认开启。
  bool enabled;

  /// 观看阈值（分钟），默认 30。
  int thresholdMinutes;

  /// 已累计的观看时长。
  Duration accumulated = Duration.zero;

  /// 当前处于第几次弹题（从 1 开始）。
  int attempt = 1;

  /// 弹题是否正在展示。
  bool quizActive = false;

  /// 当前这次弹题需要答的题目数量：第 n 次为 n + 2。
  int get questionCount => attempt + 2;

  /// 观看阈值对应的时长。
  Duration get threshold => Duration(minutes: thresholdMinutes);

  /// 累计观看时长。返回 true 表示达到阈值，应当暂停播放并弹题。
  bool tick(Duration delta) {
    if (!enabled || quizActive || delta.isNegative) {
      return false;
    }
    accumulated += delta;
    return accumulated >= threshold;
  }

  /// 开始一轮弹题（重新从第 1 次计数）。
  void startQuiz() {
    quizActive = true;
    attempt = 1;
  }

  /// 提交本轮作答结果。
  ///
  /// [questions] 本轮题目，[selectedIndexes] 各题所选下标。
  /// 返回 true 表示全部答对：关闭弹窗、清零计时、重置次数。
  /// 返回 false 表示存在错误：[attempt] 递增，下次弹出 n + 2 道题。
  bool submitAnswers(List<Question> questions, List<int> selectedIndexes) {
    if (questions.length != selectedIndexes.length) {
      throw ArgumentError('题目与答案数量不一致');
    }
    bool allCorrect = true;
    for (int i = 0; i < questions.length; i++) {
      if (!questions[i].isCorrect(selectedIndexes[i])) {
        allCorrect = false;
        break;
      }
    }
    if (allCorrect) {
      quizActive = false;
      accumulated = Duration.zero;
      attempt = 1;
      return true;
    }
    attempt++;
    return false;
  }

  /// 关闭防沉迷时清空状态（不影响其他系统功能）。
  void reset() {
    accumulated = Duration.zero;
    attempt = 1;
    quizActive = false;
  }
}
