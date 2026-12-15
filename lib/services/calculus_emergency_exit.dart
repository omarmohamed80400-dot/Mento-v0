import 'dart:math';

/// A generated definite-integral question used by the Calculus Emergency Exit.
class CalculusQuestion {
  const CalculusQuestion({
    required this.prompt,
    required this.answer,
    required this.options,
    required this.explanation,
    required this.level,
  });

  final String prompt;
  final int answer;
  final List<String> options;
  final String explanation;
  final int level;
}

/// Pure cooldown/difficulty policy for wrong emergency-exit answers.
///
/// After the n-th wrong answer the user must wait `15s * 2^(n-1)`, capped at
/// five minutes, and the next equation is one difficulty level harder. The
/// values are persisted by the controller so relaunching cannot bypass them.
class EmergencyExitPolicy {
  EmergencyExitPolicy._();

  static const int baseCooldownSeconds = 15;
  static const int maxCooldownSeconds = 300;
  static const int maxLevel = 2;

  /// Penalty applied after [totalWrong] wrong answers in this cooldown window.
  static int cooldownSecondsFor(int totalWrong) {
    if (totalWrong <= 0) return 0;
    final exponent = (totalWrong - 1).clamp(0, 10);
    final seconds = baseCooldownSeconds * (1 << exponent);
    return min(seconds, maxCooldownSeconds);
  }

  static DateTime? cooldownUntil(int totalWrong, DateTime now) {
    final seconds = cooldownSecondsFor(totalWrong);
    if (seconds == 0) return null;
    return now.add(Duration(seconds: seconds));
  }

  static int difficultyFor(int totalWrong) {
    if (totalWrong <= 0) return 0;
    if (totalWrong == 1) return 1;
    return maxLevel;
  }
}

/// Generates integer-answer definite integrals with increasing difficulty.
///
/// - Level 0: ∫₀ᵇ (2ax + c) dx      = a·b² + c·b
/// - Level 1: ∫₀ᵇ (3ax² + c) dx     = a·b³ + c·b
/// - Level 2: ∫₀ᵇ (4ax³ + c) dx     = a·b⁴ + c·b
class CalculusQuestionGenerator {
  CalculusQuestionGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  CalculusQuestion generate({int level = 0}) {
    final safeLevel = level.clamp(0, EmergencyExitPolicy.maxLevel);
    if (safeLevel == 0) return _levelZero();
    if (safeLevel == 1) return _levelOne();
    return _levelTwo();
  }

  CalculusQuestion _levelZero() {
    final a = 1 + _random.nextInt(4);
    final b = 2 + _random.nextInt(4);
    final c = 1 + _random.nextInt(5);
    final coefficient = 2 * a;
    final answer = a * b * b + c * b;
    return _build(
      level: 0,
      prompt: '∫₀$b ($coefficient x + $c) dx = ?',
      answer: answer,
      explanation: '∫₀$b ($coefficient x + $c) dx = [${a}x² + ${c}x]₀$b = $answer',
    );
  }

  CalculusQuestion _levelOne() {
    final a = 1 + _random.nextInt(3);
    final b = 2 + _random.nextInt(3);
    final c = 1 + _random.nextInt(4);
    final coefficient = 3 * a;
    final answer = a * b * b * b + c * b;
    return _build(
      level: 1,
      prompt: '∫₀$b ($coefficient x² + $c) dx = ?',
      answer: answer,
      explanation: '∫₀$b ($coefficient x² + $c) dx = [${a}x³ + ${c}x]₀$b = $answer',
    );
  }

  CalculusQuestion _levelTwo() {
    final a = 1 + _random.nextInt(2);
    final b = 2 + _random.nextInt(2);
    final c = 1 + _random.nextInt(3);
    final coefficient = 4 * a;
    final answer = a * b * b * b * b + c * b;
    return _build(
      level: 2,
      prompt: '∫₀$b ($coefficient x³ + $c) dx = ?',
      answer: answer,
      explanation: '∫₀$b ($coefficient x³ + $c) dx = [${a}x⁴ + ${c}x]₀$b = $answer',
    );
  }

  CalculusQuestion _build({
    required int level,
    required String prompt,
    required int answer,
    required String explanation,
  }) {
    final options = <int>{answer};
    final spreads = <int>[2, 3, 5, 7, 11, 13, 17, 19, answer ~/ 4, -answer ~/ 3];
    // Deterministic-ish scaling: small answers get small offsets so options
    // remain plausible, large answers get proportional offsets.
    final magnitude = max(2, answer ~/ 6);
    final offsets = <int>{
      ...spreads.where((s) => s < max(18, magnitude)),
      magnitude,
      -magnitude,
      magnitude + 1,
      -(magnitude + 2),
    }.where((o) => o != 0).toList()..shuffle(_random);

    for (final offset in offsets) {
      final candidate = answer + offset;
      if (candidate > 0 && candidate != answer) options.add(candidate);
      if (options.length >= 4) break;
    }
    var bump = 1;
    while (options.length < 4) {
      if (answer + bump > 0) options.add(answer + bump);
      bump++;
    }
    final shuffled = options.toList()..shuffle(_random);
    return CalculusQuestion(
      prompt: prompt,
      answer: answer,
      options: shuffled.map((o) => o.toString()).toList(growable: false),
      explanation: explanation,
      level: level,
    );
  }
}
