/// 题目数据模型：对应题库 JSON 中的一道题。
class Question {
  const Question({
    required this.id,
    required this.subject,
    required this.question,
    required this.options,
    required this.answerIndex,
    this.explanation,
  });

  /// 题目唯一 ID。
  final String id;

  /// 学科：语文 / 数学 / 英语。
  final String subject;

  /// 题干。
  final String question;

  /// 选项列表。
  final List<String> options;

  /// 正确选项的下标（从 0 开始）。
  final int answerIndex;

  /// 解析（可选）。
  final String? explanation;

  factory Question.fromJson(Map<String, dynamic> json) {
    return Question(
      id: json['id'] as String,
      subject: json['subject'] as String,
      question: json['question'] as String,
      options: (json['options'] as List<dynamic>)
          .map((dynamic e) => e as String)
          .toList(growable: false),
      answerIndex: json['answerIndex'] as int,
      explanation: json['explanation'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'subject': subject,
        'question': question,
        'options': options,
        'answerIndex': answerIndex,
        if (explanation != null) 'explanation': explanation,
      };

  /// 判断用户选择的下标是否正确。
  bool isCorrect(int selectedIndex) => selectedIndex == answerIndex;

  @override
  String toString() => 'Question($id, $subject, $question)';
}
