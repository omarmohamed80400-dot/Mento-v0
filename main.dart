// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ============================================================================
//  NEON GRID XO
//  A complete glassmorphism tic-tac-toe arcade in one Flutter file.
//  Built exclusively with the Flutter SDK: no packages, no images, no setup.
//  Made by Team 2.
// ============================================================================

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF0B0F19),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const XoApp());
}

/// Small alpha helper so the game keeps its glow layers readable everywhere.
Color _alpha(Color color, double opacity) =>
    color.withAlpha((opacity.clamp(0.0, 1.0) * 255).round());

const Color _ink = Color(0xFF05070D);
const Color _deepSpace = Color(0xFF0B0F19);

// ============================================================================
//  MODELS & ENUMS
// ============================================================================

enum XoMark { x, o }

extension XoMarkX on XoMark {
  String get label => this == XoMark.x ? 'X' : 'O';
  String get word => this == XoMark.x ? 'X' : 'O';
  XoMark get other => this == XoMark.x ? XoMark.o : XoMark.x;
}

enum XoGameMode { pvp, ai }

extension XoGameModeX on XoGameMode {
  String get label => this == XoGameMode.pvp ? '2 Player' : 'Vs AI';
  String get hint => this == XoGameMode.pvp ? 'Local duel' : 'Solo mission';
}

enum XoDifficulty { easy, medium, impossible }

extension XoDifficultyX on XoDifficulty {
  String get label {
    switch (this) {
      case XoDifficulty.easy:
        return 'Easy';
      case XoDifficulty.medium:
        return 'Medium';
      case XoDifficulty.impossible:
        return 'Impossible';
    }
  }

  String get blurb {
    switch (this) {
      case XoDifficulty.easy:
        return 'Plays on instinct. A friendly warm-up.';
      case XoDifficulty.medium:
        return 'Takes wins and blocks threats immediately.';
      case XoDifficulty.impossible:
        return 'Alpha-beta search. On 3x3, nobody beats it.';
    }
  }
}

enum XoOutcome { xWin, oWin, draw }

extension XoOutcomeX on XoOutcome {
  XoMark? get mark {
    switch (this) {
      case XoOutcome.xWin:
        return XoMark.x;
      case XoOutcome.oWin:
        return XoMark.o;
      case XoOutcome.draw:
        return null;
    }
  }
}

// ============================================================================
//  NEON PALETTES
// ============================================================================

class XoPalette {
  const XoPalette({
    required this.name,
    required this.tagline,
    required this.background,
    required this.backgroundAlt,
    required this.xColor,
    required this.oColor,
    required this.accent,
    required this.danger,
  });

  final String name;
  final String tagline;
  final Color background;
  final Color backgroundAlt;
  final Color xColor;
  final Color oColor;
  final Color accent;
  final Color danger;

  Color get text => const Color(0xFFF4F8FF);
  Color get muted => _alpha(text, 0.58);
  Color get xSoft => Color.lerp(xColor, Colors.white, 0.42)!;
  Color get oSoft => Color.lerp(oColor, Colors.white, 0.36)!;
}

const List<XoPalette> xoPalettes = <XoPalette>[
  XoPalette(
    name: 'Cyber Neon',
    tagline: 'Cyan current / coral static',
    background: _deepSpace,
    backgroundAlt: Color(0xFF111827),
    xColor: Color(0xFF00F5D4),
    oColor: Color(0xFFFF2A85),
    accent: Color(0xFF7B61FF),
    danger: Color(0xFFFF3B5C),
  ),
  XoPalette(
    name: 'Emerald & Gold',
    tagline: 'Forest glass / royal gold',
    background: Color(0xFF061310),
    backgroundAlt: Color(0xFF0C211B),
    xColor: Color(0xFF3DFFA2),
    oColor: Color(0xFFFFC857),
    accent: Color(0xFF1FB6A6),
    danger: Color(0xFFFF5D6C),
  ),
  XoPalette(
    name: 'Synthwave',
    tagline: 'Laser aqua / sunset flare',
    background: Color(0xFF100A1F),
    backgroundAlt: Color(0xFF1C1038),
    xColor: Color(0xFF4AF4FF),
    oColor: Color(0xFFFF6A3D),
    accent: Color(0xFFFF3CC8),
    danger: Color(0xFFFF405C),
  ),
];

// ============================================================================
//  SETTINGS & SCOREBOARD (ChangeNotifiers shared by both screens)
// ============================================================================

class XoSettings extends ChangeNotifier {
  XoGameMode _mode = XoGameMode.ai;
  XoDifficulty _difficulty = XoDifficulty.medium;
  int _dimension = 3;
  int _blitzSeconds = 0; // 0 = off, 5 or 10 = seconds per turn.
  int _paletteIndex = 0;
  bool _haptics = true;

  XoGameMode get mode => _mode;
  XoDifficulty get difficulty => _difficulty;
  int get dimension => _dimension;
  int get blitzSeconds => _blitzSeconds;
  int get paletteIndex => _paletteIndex;
  bool get haptics => _haptics;
  bool get isAi => _mode == XoGameMode.ai;
  bool get blitzEnabled => _blitzSeconds > 0;
  XoPalette get palette => xoPalettes[_paletteIndex];
  int get winLength => _dimension;

  void setMode(XoGameMode value) {
    if (_mode == value) return;
    _mode = value;
    notifyListeners();
  }

  void setDifficulty(XoDifficulty value) {
    if (_difficulty == value) return;
    _difficulty = value;
    notifyListeners();
  }

  void setDimension(int value) {
    if (value != 3 && value != 4) return;
    if (_dimension == value) return;
    _dimension = value;
    notifyListeners();
  }

  void setBlitzSeconds(int value) {
    if (value != 0 && value != 5 && value != 10) return;
    if (_blitzSeconds == value) return;
    _blitzSeconds = value;
    notifyListeners();
  }

  void setPaletteIndex(int value) {
    if (value < 0 || value >= xoPalettes.length || _paletteIndex == value) {
      return;
    }
    _paletteIndex = value;
    notifyListeners();
  }

  void setHaptics(bool value) {
    if (_haptics == value) return;
    _haptics = value;
    notifyListeners();
  }
}

class XoScoreboard extends ChangeNotifier {
  int _xWins = 0;
  int _oWins = 0;
  int _draws = 0;
  XoMark? _streakOwner;
  int _streak = 0;
  int _bestStreak = 0;

  int get xWins => _xWins;
  int get oWins => _oWins;
  int get draws => _draws;
  XoMark? get streakOwner => _streakOwner;
  int get streak => _streak;
  int get bestStreak => _bestStreak;

  String get streakLabel {
    if (_streakOwner == null || _streak == 0) return 'No active streak';
    return '${_streakOwner!.label} on a $_streak-win streak';
  }

  void record(XoOutcome outcome) {
    final mark = outcome.mark;
    if (mark == null) {
      _draws++;
      _streakOwner = null;
      _streak = 0;
    } else {
      if (mark == XoMark.x) {
        _xWins++;
      } else {
        _oWins++;
      }
      if (_streakOwner == mark) {
        _streak++;
      } else {
        _streakOwner = mark;
        _streak = 1;
      }
      if (_streak > _bestStreak) _bestStreak = _streak;
    }
    notifyListeners();
  }

  void reset() {
    _xWins = 0;
    _oWins = 0;
    _draws = 0;
    _streakOwner = null;
    _streak = 0;
    _bestStreak = 0;
    notifyListeners();
  }
}

// ============================================================================
//  RULES
// ============================================================================

class XoRules {
  const XoRules._();

  /// Returns every winning line for a square board.
  /// 3x3 -> rows, columns and the two long diagonals.
  /// 4x4 -> 4 rows, 4 columns and the two long diagonals.
  static List<List<int>> winningLines(int dimension) {
    final lines = <List<int>>[];
    for (var row = 0; row < dimension; row++) {
      lines.add(
        List<int>.generate(dimension, (col) => row * dimension + col),
      );
    }
    for (var col = 0; col < dimension; col++) {
      lines.add(
        List<int>.generate(dimension, (row) => row * dimension + col),
      );
    }
    lines.add(List<int>.generate(dimension, (i) => i * dimension + i));
    lines.add(
      List<int>.generate(dimension, (i) => i * dimension + (dimension - 1 - i)),
    );
    return lines;
  }

  /// Returns the completed line (length = dimension) or null.
  static List<int>? winningLine(List<XoMark?> board, int dimension) {
    for (final line in winningLines(dimension)) {
      final first = board[line.first];
      if (first == null) continue;
      var complete = true;
      for (var i = 1; i < line.length; i++) {
        if (board[line[i]] != first) {
          complete = false;
          break;
        }
      }
      if (complete) return line;
    }
    return null;
  }

  static bool isFull(List<XoMark?> board) => !board.contains(null);
}

// ============================================================================
//  AI ENGINE
//  Easy      -> uniformly random valid move.
//  Medium    -> immediate win, then immediate block, then a light heuristic.
//  Impossible-> 3x3: full minimax with alpha-beta pruning (never loses).
//               4x4: immediate win/block + depth-4 alpha-beta with heuristics.
// ============================================================================

class XoAiEngine {
  const XoAiEngine._();

  static const double _infinity = 1000000000.0;
  static const double _winScore = 100000.0;

  // Slight centre bias for 4x4 move ordering and positional evaluation.
  static const List<int> _weights4 = <int>[
    1,
    2,
    2,
    1,
    2,
    4,
    4,
    2,
    2,
    4,
    4,
    2,
    1,
    2,
    2,
    1,
  ];

  static int? chooseMove({
    required List<XoMark?> board,
    required int dimension,
    required XoDifficulty difficulty,
    required XoMark aiMark,
    required XoMark humanMark,
    math.Random? random,
  }) {
    final rng = random ?? math.Random();
    final empties = <int>[
      for (var i = 0; i < board.length; i++)
        if (board[i] == null) i,
    ];
    if (empties.isEmpty) return null;

    if (difficulty == XoDifficulty.easy) {
      return empties[rng.nextInt(empties.length)];
    }

    final lines = XoRules.winningLines(dimension);

    // 1. Win now if possible.
    final winningMoves = _winningMoves(board, aiMark, lines);
    if (winningMoves.isNotEmpty) {
      return winningMoves[rng.nextInt(winningMoves.length)];
    }

    // 2. Block the opponent's immediate win.
    final threats = _winningMoves(board, humanMark, lines);
    if (threats.isNotEmpty) {
      if (threats.length == 1) return threats.first;
      return _bestHeuristicMove(
        board: board,
        candidates: threats,
        dimension: dimension,
        aiMark: aiMark,
        humanMark: humanMark,
        lines: lines,
        rng: rng,
        topChoices: 1,
      );
    }

    // 3. No immediate tactics: delegate by board size and difficulty.
    if (dimension == 3) {
      if (difficulty == XoDifficulty.medium) {
        return _lightHeuristicMove(
          board: board,
          candidates: empties,
          aiMark: aiMark,
          humanMark: humanMark,
          lines: lines,
          rng: rng,
        );
      }
      return _minimaxMove(
        board: board,
        aiMark: aiMark,
        humanMark: humanMark,
        rng: rng,
      );
    }

    if (difficulty == XoDifficulty.medium) {
      return _bestHeuristicMove(
        board: board,
        candidates: empties,
        dimension: dimension,
        aiMark: aiMark,
        humanMark: humanMark,
        lines: lines,
        rng: rng,
        topChoices: 2,
      );
    }

    return _searchBestMove(
      board: board,
      dimension: dimension,
      aiMark: aiMark,
      humanMark: humanMark,
      lines: lines,
      rng: rng,
      depth: 4,
    );
  }

  /// All empty cells where [player] would immediately complete a line.
  static List<int> _winningMoves(
    List<XoMark?> board,
    XoMark player,
    List<List<int>> lines,
  ) {
    final moves = <int>{};
    for (final line in lines) {
      var playerCount = 0;
      var emptyCell = -1;
      var blocked = false;
      for (final cell in line) {
        final mark = board[cell];
        if (mark == player) {
          playerCount++;
        } else if (mark == null) {
          emptyCell = cell;
        } else {
          blocked = true;
          break;
        }
      }
      if (!blocked && playerCount == line.length - 1 && emptyCell != -1) {
        moves.add(emptyCell);
      }
    }
    return moves.toList();
  }

  static XoMark? _winnerOnLines(
    List<XoMark?> board,
    List<List<int>> lines,
  ) {
    for (final line in lines) {
      final first = board[line.first];
      if (first == null) continue;
      var complete = true;
      for (var i = 1; i < line.length; i++) {
        if (board[line[i]] != first) {
          complete = false;
          break;
        }
      }
      if (complete) return first;
    }
    return null;
  }

  static List<int> _orderedEmpties(List<XoMark?> board, int dimension) {
    final moves = <int>[
      for (var i = 0; i < board.length; i++)
        if (board[i] == null) i,
    ];
    if (dimension == 4) {
      moves.sort((a, b) => _weights4[b].compareTo(_weights4[a]));
    }
    return moves;
  }

  static double _evaluate({
    required List<XoMark?> board,
    required XoMark aiMark,
    required XoMark humanMark,
    required List<List<int>> lines,
  }) {
    var score = 0.0;

    for (final line in lines) {
      var aiCount = 0;
      var humanCount = 0;
      for (final cell in line) {
        final mark = board[cell];
        if (mark == aiMark) {
          aiCount++;
        } else if (mark == humanMark) {
          humanCount++;
        }
      }
      if (aiCount > 0 && humanCount > 0) continue;
      if (aiCount > 0) {
        score += _lineWeight(aiCount);
      } else if (humanCount > 0) {
        // Defence is weighted slightly higher so ties favour blocking.
        score -= _lineWeight(humanCount) * 1.08;
      }
    }

    var positional = 0.0;
    for (var i = 0; i < board.length; i++) {
      final mark = board[i];
      if (mark == aiMark) {
        positional += _weights4[i];
      } else if (mark == humanMark) {
        positional -= _weights4[i];
      }
    }
    score += positional * 0.35;
    return score;
  }

  static double _lineWeight(int count) {
    switch (count) {
      case 1:
        return 1.0;
      case 2:
        return 5.0;
      case 3:
        return 26.0;
      default:
        return 420.0;
    }
  }

  /// One-ply heuristic used by Medium on 4x4 (top two moves, so it is
  /// competent but still beatable).
  static int _bestHeuristicMove({
    required List<XoMark?> board,
    required List<int> candidates,
    required int dimension,
    required XoMark aiMark,
    required XoMark humanMark,
    required List<List<int>> lines,
    required math.Random rng,
    int topChoices = 1,
  }) {
    final scored = <MapEntry<int, double>>[];
    for (final cell in candidates) {
      board[cell] = aiMark;
      final value = _evaluate(
        board: board,
        aiMark: aiMark,
        humanMark: humanMark,
        lines: lines,
      );
      board[cell] = null;
      scored.add(MapEntry<int, double>(cell, value));
    }
    scored.sort((a, b) => b.value.compareTo(a.value));
    final poolSize = math.min(math.max(1, topChoices), scored.length);
    return scored[rng.nextInt(poolSize)].key;
  }

  /// Medium on 3x3: after tactics fail, prefer the centre and corners so the
  /// AI feels awake, then pick randomly among the best class of squares.
  static int _lightHeuristicMove({
    required List<XoMark?> board,
    required List<int> candidates,
    required XoMark aiMark,
    required XoMark humanMark,
    required List<List<int>> lines,
    required math.Random rng,
  }) {
    if (candidates.contains(4)) return 4;
    final corners = <int>[0, 2, 6, 8].where(candidates.contains).toList();
    if (corners.isNotEmpty) return corners[rng.nextInt(corners.length)];
    return candidates[rng.nextInt(candidates.length)];
  }

  // --------------------------------------------------------------------------
  // 3x3: Minimax + alpha-beta pruning.
  // --------------------------------------------------------------------------

  static int? _minimaxMove({
    required List<XoMark?> board,
    required XoMark aiMark,
    required XoMark humanMark,
    required math.Random rng,
  }) {
    final working = List<XoMark?>.of(board);
    var bestScore = -1000000;
    final bestMoves = <int>[];

    for (final cell in _orderedEmpties(working, 3)) {
      working[cell] = aiMark;
      final score = _minimax(
        board: working,
        depth: 1,
        isMaximizing: false,
        aiMark: aiMark,
        humanMark: humanMark,
        alpha: -1000000,
        beta: 1000000,
      );
      working[cell] = null;

      if (score > bestScore) {
        bestScore = score;
        bestMoves
          ..clear()
          ..add(cell);
      } else if (score == bestScore) {
        bestMoves.add(cell);
      }
    }

    if (bestMoves.isEmpty) return null;
    return bestMoves[rng.nextInt(bestMoves.length)];
  }

  static int _minimax({
    required List<XoMark?> board,
    required int depth,
    required bool isMaximizing,
    required XoMark aiMark,
    required XoMark humanMark,
    required int alpha,
    required int beta,
  }) {
    final line = XoRules.winningLine(board, 3);
    if (line != null) {
      final winner = board[line.first];
      // Prefer faster wins and slower losses.
      return winner == aiMark ? 10 - depth : depth - 10;
    }
    if (!board.contains(null)) return 0;

    if (isMaximizing) {
      var value = -1000000;
      var localAlpha = alpha;
      for (var cell = 0; cell < 9; cell++) {
        if (board[cell] != null) continue;
        board[cell] = aiMark;
        final score = _minimax(
          board: board,
          depth: depth + 1,
          isMaximizing: false,
          aiMark: aiMark,
          humanMark: humanMark,
          alpha: localAlpha,
          beta: beta,
        );
        board[cell] = null;
        if (score > value) value = score;
        if (value > localAlpha) localAlpha = value;
        if (beta <= localAlpha) break;
      }
      return value;
    }

    var value = 1000000;
    var localBeta = beta;
    for (var cell = 0; cell < 9; cell++) {
      if (board[cell] != null) continue;
      board[cell] = humanMark;
      final score = _minimax(
        board: board,
        depth: depth + 1,
        isMaximizing: true,
        aiMark: aiMark,
        humanMark: humanMark,
        alpha: alpha,
        beta: localBeta,
      );
      board[cell] = null;
      if (score < value) value = score;
      if (value < localBeta) localBeta = value;
      if (localBeta <= alpha) break;
    }
    return value;
  }

  // --------------------------------------------------------------------------
  // 4x4: depth-limited alpha-beta search guided by line heuristics.
  // --------------------------------------------------------------------------

  static int? _searchBestMove({
    required List<XoMark?> board,
    required int dimension,
    required XoMark aiMark,
    required XoMark humanMark,
    required List<List<int>> lines,
    required math.Random rng,
    required int depth,
  }) {
    final working = List<XoMark?>.of(board);
    var bestScore = -_infinity;
    final bestMoves = <int>[];
    var alpha = -_infinity;

    for (final cell in _orderedEmpties(working, dimension)) {
      working[cell] = aiMark;
      final score = _alphaBeta(
        board: working,
        depth: depth - 1,
        alpha: alpha,
        beta: _infinity,
        isMaximizing: false,
        aiMark: aiMark,
        humanMark: humanMark,
        dimension: dimension,
        lines: lines,
      );
      working[cell] = null;

      if (score > bestScore + 0.0001) {
        bestScore = score;
        bestMoves
          ..clear()
          ..add(cell);
      } else if ((score - bestScore).abs() <= 0.0001) {
        bestMoves.add(cell);
      }
      if (bestScore > alpha) alpha = bestScore;
    }

    if (bestMoves.isEmpty) return null;
    return bestMoves[rng.nextInt(bestMoves.length)];
  }

  static double _alphaBeta({
    required List<XoMark?> board,
    required int depth,
    required double alpha,
    required double beta,
    required bool isMaximizing,
    required XoMark aiMark,
    required XoMark humanMark,
    required int dimension,
    required List<List<int>> lines,
  }) {
    final winner = _winnerOnLines(board, lines);
    if (winner != null) {
      // Remaining depth is larger for wins found sooner.
      return winner == aiMark ? _winScore + depth : -_winScore - depth;
    }
    if (depth <= 0) {
      return _evaluate(
        board: board,
        aiMark: aiMark,
        humanMark: humanMark,
        lines: lines,
      );
    }

    final moves = _orderedEmpties(board, dimension);
    if (moves.isEmpty) {
      return _evaluate(
        board: board,
        aiMark: aiMark,
        humanMark: humanMark,
        lines: lines,
      );
    }

    if (isMaximizing) {
      var value = -_infinity;
      var localAlpha = alpha;
      for (final cell in moves) {
        board[cell] = aiMark;
        final score = _alphaBeta(
          board: board,
          depth: depth - 1,
          alpha: localAlpha,
          beta: beta,
          isMaximizing: false,
          aiMark: aiMark,
          humanMark: humanMark,
          dimension: dimension,
          lines: lines,
        );
        board[cell] = null;
        if (score > value) value = score;
        if (value > localAlpha) localAlpha = value;
        if (localAlpha >= beta) break;
      }
      return value;
    }

    var value = _infinity;
    var localBeta = beta;
    for (final cell in moves) {
      board[cell] = humanMark;
      final score = _alphaBeta(
        board: board,
        depth: depth - 1,
        alpha: alpha,
        beta: localBeta,
        isMaximizing: true,
        aiMark: aiMark,
        humanMark: humanMark,
        dimension: dimension,
        lines: lines,
      );
      board[cell] = null;
      if (score < value) value = score;
      if (value < localBeta) localBeta = value;
      if (alpha >= localBeta) break;
    }
    return value;
  }
}

// ============================================================================
//  SHARED GLASS UI
// ============================================================================

class XoApp extends StatefulWidget {
  const XoApp({super.key});

  @override
  State<XoApp> createState() => _XoAppState();
}

class _XoAppState extends State<XoApp> {
  final XoSettings _settings = XoSettings();
  final XoScoreboard _scoreboard = XoScoreboard();

  @override
  void dispose() {
    _settings.dispose();
    _scoreboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _settings,
      builder: (context, _) {
        final p = _settings.palette;
        return MaterialApp(
          title: 'Neon Grid XO',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.dark,
            useMaterial3: true,
            scaffoldBackgroundColor: p.background,
            fontFamily: 'monospace',
            colorScheme: ColorScheme.fromSeed(
              seedColor: p.xColor,
              brightness: Brightness.dark,
              surface: p.backgroundAlt,
            ),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
          ),
          home: HomeScreen(settings: _settings, scoreboard: _scoreboard),
        );
      },
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    required this.palette,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
    this.borderColor,
    this.glow = 0.0,
  });

  final Widget child;
  final XoPalette palette;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? borderColor;
  final double glow;

  @override
  Widget build(BuildContext context) {
    final border = borderColor ?? _alpha(palette.xColor, 0.22 + glow * 0.45);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: _alpha(palette.xColor, 0.05 + glow * 0.2),
            blurRadius: 26 + glow * 18,
            spreadRadius: glow * 2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  _alpha(Colors.white, 0.09),
                  _alpha(palette.backgroundAlt, 0.62),
                  _alpha(Colors.white, 0.025),
                ],
              ),
              border: Border.all(color: border, width: 1.2),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class CyberBackground extends StatelessWidget {
  const CyberBackground({super.key, required this.palette, this.child});

  final XoPalette palette;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.background,
            palette.backgroundAlt,
            palette.background
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: CustomPaint(painter: GridBackdropPainter(palette: palette)),
          ),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class GridBackdropPainter extends CustomPainter {
  const GridBackdropPainter({required this.palette});
  final XoPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final topGlow = Offset(size.width * 0.08, size.height * 0.12);
    final bottomGlow = Offset(size.width * 0.94, size.height * 0.74);
    final topRadius = size.shortestSide * 0.62;
    final bottomRadius = size.shortestSide * 0.7;

    canvas.drawCircle(
      topGlow,
      topRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [_alpha(palette.xColor, 0.16), Colors.transparent],
        ).createShader(Rect.fromCircle(center: topGlow, radius: topRadius)),
    );
    canvas.drawCircle(
      bottomGlow,
      bottomRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [_alpha(palette.oColor, 0.15), Colors.transparent],
        ).createShader(
            Rect.fromCircle(center: bottomGlow, radius: bottomRadius)),
    );

    final grid = Paint()
      ..color = _alpha(palette.xColor, 0.04)
      ..strokeWidth = 1;
    const step = 46.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // Faint perspective horizon lines in the lower third.
    final horizon = Paint()
      ..color = _alpha(palette.accent, 0.05)
      ..strokeWidth = 1;
    for (var i = 0; i < 7; i++) {
      final y = size.height * 0.68 + i * i * 5.5;
      if (y < size.height) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), horizon);
      }
    }
  }

  @override
  bool shouldRepaint(covariant GridBackdropPainter oldDelegate) =>
      oldDelegate.palette != palette;
}

class SignatureBadge extends StatelessWidget {
  const SignatureBadge(
      {super.key, required this.palette, this.compact = false});
  final XoPalette palette;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 9, vertical: 5)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          colors: [
            _alpha(palette.xColor, 0.18),
            _alpha(palette.oColor, 0.18),
          ],
        ),
        border: Border.all(color: _alpha(palette.xColor, 0.42)),
        boxShadow: [
          BoxShadow(color: _alpha(palette.xColor, 0.12), blurRadius: 16),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 5 : 7,
            height: compact ? 5 : 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.xColor,
              boxShadow: [BoxShadow(color: palette.xColor, blurRadius: 8)],
            ),
          ),
          SizedBox(width: compact ? 5 : 8),
          Text(
            'Made by Team 2',
            key: Key(compact ? 'signature-compact' : 'signature-main'),
            style: TextStyle(
              color: palette.text,
              fontSize: compact ? 9.5 : 12.5,
              fontWeight: FontWeight.w900,
              letterSpacing: compact ? 0.4 : 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.palette,
    this.icon,
    this.expand = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final XoPalette palette;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected
                ? _alpha(palette.xColor, 0.16)
                : _alpha(Colors.white, 0.04),
            border: Border.all(
              color: selected ? palette.xColor : _alpha(Colors.white, 0.12),
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _alpha(palette.xColor, 0.26),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: selected ? palette.xColor : palette.muted,
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: selected ? palette.text : palette.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NeonButton extends StatelessWidget {
  const NeonButton({
    super.key,
    required this.label,
    required this.palette,
    required this.onPressed,
    this.icon,
    this.primary = true,
  });

  final String label;
  final XoPalette palette;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.45,
          duration: const Duration(milliseconds: 150),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: primary
                  ? LinearGradient(colors: [palette.xColor, palette.oColor])
                  : null,
              color: primary ? null : _alpha(Colors.white, 0.055),
              border:
                  primary ? null : Border.all(color: _alpha(palette.text, 0.2)),
              boxShadow: primary
                  ? [
                      BoxShadow(
                        color: _alpha(palette.xColor, 0.32),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: primary ? _ink : palette.text),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: primary ? _ink : palette.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.kicker,
    required this.title,
    required this.palette,
    this.trailing,
  });

  final String kicker;
  final String title;
  final XoPalette palette;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kicker.toUpperCase(),
                style: TextStyle(
                  color: palette.xColor,
                  fontSize: 9.5,
                  letterSpacing: 2.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                style: TextStyle(
                  color: palette.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ============================================================================
//  HOME / SETUP SCREEN
// ============================================================================

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.scoreboard,
  });

  final XoSettings settings;
  final XoScoreboard scoreboard;

  void _start(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: GameScreen(settings: settings, scoreboard: scoreboard),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([settings, scoreboard]),
      builder: (context, _) {
        final p = settings.palette;
        return Scaffold(
          body: CyberBackground(
            palette: p,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHero(p),
                        const SizedBox(height: 18),
                        _buildSetup(p),
                        const SizedBox(height: 14),
                        _buildScoreboard(p),
                        const SizedBox(height: 16),
                        NeonButton(
                          key: const Key('start-game'),
                          label: settings.isAi
                              ? 'START VS ${settings.difficulty.label.toUpperCase()} AI'
                              : 'START LOCAL DUEL',
                          icon: Icons.play_arrow_rounded,
                          palette: p,
                          onPressed: () => _start(context),
                        ),
                        const SizedBox(height: 22),
                        Center(child: SignatureBadge(palette: p)),
                        const SizedBox(height: 4),
                        Center(
                          child: Text(
                            'No downloads. No mercy.',
                            style: TextStyle(
                              color: _alpha(p.text, 0.35),
                              fontSize: 9.5,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHero(XoPalette p) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _alpha(Colors.white, 0.055),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _alpha(Colors.white, 0.14)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.xColor,
                  boxShadow: [BoxShadow(color: p.xColor, blurRadius: 7)],
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'CYBER ARCADE  //  01',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            colors: [p.xSoft, p.text, p.oSoft],
          ).createShader(bounds),
          child: const Text(
            'NEON\nGRID',
            style: TextStyle(
              color: Colors.white,
              fontSize: 46,
              height: 0.92,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'TIC · TAC · TOE',
          style: TextStyle(
            color: p.xColor,
            fontSize: 11.5,
            letterSpacing: 3.1,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 270),
          child: Text(
            'Outsmart the grid. Claim the streak. Leave nothing to chance.',
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.45),
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 400;
        final artSize = wide ? 174.0 : 156.0;
        final art = _HeroBoard(palette: p, size: artSize);
        if (wide) {
          return Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 10),
              art,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            const SizedBox(height: 12),
            Center(child: art),
          ],
        );
      },
    );
  }

  Widget _buildSetup(XoPalette p) {
    final d = settings.dimension;
    final diff = settings.difficulty;
    return GlassCard(
      palette: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            kicker: 'Match setup',
            title: 'Build your battle',
            palette: p,
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: ChoiceChipX(
                  key: const Key('mode-pvp'),
                  label: '2 Players',
                  icon: Icons.people_alt_rounded,
                  selected: settings.mode == XoGameMode.pvp,
                  palette: p,
                  onTap: () {
                    if (settings.haptics) HapticFeedback.lightImpact();
                    settings.setMode(XoGameMode.pvp);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChipX(
                  key: const Key('mode-ai'),
                  label: 'Vs AI',
                  icon: Icons.memory_rounded,
                  selected: settings.mode == XoGameMode.ai,
                  palette: p,
                  onTap: () {
                    if (settings.haptics) HapticFeedback.lightImpact();
                    settings.setMode(XoGameMode.ai);
                  },
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: !settings.isAi
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            for (final level in XoDifficulty.values) ...[
                              Expanded(
                                child: ChoiceChipX(
                                  key: Key('difficulty-${level.name}'),
                                  label: level.label,
                                  selected: diff == level,
                                  palette: p,
                                  onTap: () => settings.setDifficulty(level),
                                ),
                              ),
                              if (level != XoDifficulty.values.last)
                                const SizedBox(width: 6),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          diff.blurb,
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 11,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ChoiceChipX(
                  key: const Key('size-3'),
                  label: '3 x 3  Classic',
                  selected: d == 3,
                  palette: p,
                  onTap: () => settings.setDimension(3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChipX(
                  key: const Key('size-4'),
                  label: '4 x 4  Extended',
                  selected: d == 4,
                  palette: p,
                  onTap: () => settings.setDimension(4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          _SectionTitle(
            kicker: 'Blitz timer',
            title: 'Beat the clock',
            palette: p,
            trailing: Text(
              settings.blitzEnabled ? 'PER TURN' : 'OPTIONAL',
              style: TextStyle(
                color: settings.blitzEnabled ? p.xColor : p.muted,
                fontSize: 9,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final seconds in const [0, 5, 10]) ...[
                Expanded(
                  child: ChoiceChipX(
                    key: Key('blitz-$seconds'),
                    label: seconds == 0 ? 'Off' : '$seconds sec',
                    selected: settings.blitzSeconds == seconds,
                    palette: p,
                    onTap: () => settings.setBlitzSeconds(seconds),
                  ),
                ),
                if (seconds != 10) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 15),
          _SectionTitle(
            kicker: 'Neon palette',
            title: 'Pick your glow',
            palette: p,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < xoPalettes.length; i++) ...[
                Expanded(
                  child: _PaletteSwatch(
                    key: Key('palette-$i'),
                    // ignore: prefer_const_constructors
                    option: xoPalettes[i],
                    textColor: p.text,
                    selected: settings.paletteIndex == i,
                    onTap: () => settings.setPaletteIndex(i),
                  ),
                ),
                if (i != xoPalettes.length - 1) const SizedBox(width: 7),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 7, 5, 7),
            decoration: BoxDecoration(
              color: _alpha(Colors.white, 0.035),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _alpha(Colors.white, 0.08)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.vibration_rounded,
                  color: settings.haptics ? p.xColor : p.muted,
                  size: 19,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Haptic feedback',
                        style: TextStyle(
                          color: p.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Pulse on moves and final results',
                        style: TextStyle(color: p.muted, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('haptics-switch'),
                  value: settings.haptics,
                  activeThumbColor: p.xColor,
                  activeTrackColor: _alpha(p.xColor, 0.35),
                  inactiveThumbColor: p.muted,
                  inactiveTrackColor: _alpha(Colors.white, 0.08),
                  onChanged: settings.setHaptics,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            d == 3
                ? 'Connect 3 in a row to win.'
                : 'Connect 4 in a row to win. Heuristic AI plays a 4-ply alpha-beta search.',
            style: TextStyle(color: p.muted, fontSize: 10.5, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreboard(XoPalette p) {
    final active = scoreboard.streakOwner;
    final streakColor = active == XoMark.x
        ? p.xColor
        : active == XoMark.o
            ? p.oColor
            : p.muted;
    return GlassCard(
      palette: p,
      borderColor: _alpha(Colors.white, 0.12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            kicker: 'Live scoreboard',
            title: 'Hall of streaks',
            palette: p,
            trailing: GestureDetector(
              key: const Key('reset-stats'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (settings.haptics) HapticFeedback.lightImpact();
                scoreboard.reset();
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _alpha(Colors.white, 0.05),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _alpha(Colors.white, 0.13)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.restart_alt_rounded, size: 13, color: p.muted),
                    const SizedBox(width: 3),
                    Text(
                      'Reset Stats',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'X WINS',
                  value: '${scoreboard.xWins}',
                  color: p.xColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  label: 'O WINS',
                  value: '${scoreboard.oWins}',
                  color: p.oColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  label: 'DRAWS',
                  value: '${scoreboard.draws}',
                  color: p.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _alpha(streakColor, 0.09),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _alpha(streakColor, 0.26)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  color: streakColor,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    scoreboard.streakLabel,
                    key: const Key('streak-label'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'BEST ${scoreboard.bestStreak}',
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 9.5,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    super.key,
    required this.option,
    required this.textColor,
    required this.selected,
    required this.onTap,
  });

  final XoPalette option;
  final Color textColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: option.name,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: _alpha(option.backgroundAlt, 0.92),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? option.xColor : _alpha(Colors.white, 0.12),
              width: selected ? 1.7 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _alpha(option.xColor, 0.28),
                      blurRadius: 13,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _dot(option.xColor),
                  const SizedBox(width: 4),
                  _dot(option.oColor),
                  const SizedBox(width: 4),
                  _dot(option.accent),
                ],
              ),
              const SizedBox(height: 7),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  option.name.toUpperCase(),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 9,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c,
          boxShadow: [BoxShadow(color: _alpha(c, 0.7), blurRadius: 6)],
        ),
      );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: _alpha(color, 0.075),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _alpha(color, 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 22,
              height: 1,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: _alpha(Colors.white, 0.68),
                fontSize: 9,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBoard extends StatelessWidget {
  const _HeroBoard({required this.palette, required this.size});
  final XoPalette palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: HeroBoardPainter(palette: palette)),
    );
  }
}

class HeroBoardPainter extends CustomPainter {
  const HeroBoardPainter({required this.palette});
  final XoPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(28));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _alpha(palette.xColor, 0.16),
            _alpha(palette.backgroundAlt, 0.88),
            _alpha(palette.oColor, 0.14),
          ],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _alpha(palette.xColor, 0.55),
    );

    final pad = size.width * 0.14;
    final boardSide = size.width - pad * 2;
    final cell = boardSide / 3;
    final origin = Offset(pad, pad);
    final grid = Paint()
      ..color = _alpha(palette.text, 0.22)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    for (var i = 1; i < 3; i++) {
      canvas.drawLine(
        origin + Offset(i * cell, 6),
        origin + Offset(i * cell, boardSide - 6),
        grid,
      );
      canvas.drawLine(
        origin + Offset(6, i * cell),
        origin + Offset(boardSide - 6, i * cell),
        grid,
      );
    }

    Offset center(int row, int col) =>
        origin + Offset((col + 0.5) * cell, (row + 0.5) * cell);

    _heroX(canvas, center(0, 0), cell * 0.25, palette.xColor);
    _heroO(canvas, center(0, 2), cell * 0.25, palette.oColor);
    _heroX(canvas, center(1, 1), cell * 0.25, palette.xColor);
    _heroO(canvas, center(1, 0), cell * 0.25, palette.oColor);
    _heroO(canvas, center(2, 2), cell * 0.25, palette.oColor);
    _heroX(canvas, center(2, 1), cell * 0.25, palette.xColor);

    // Winning laser through the diagonal.
    final a = center(0, 0) - Offset(cell * 0.24, cell * 0.24);
    final b = center(2, 2) + Offset(cell * 0.24, cell * 0.24);
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = _alpha(palette.xColor, 0.55)
        ..strokeWidth = cell * 0.16
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // Floating status chip.
    final chip = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.12, -8, size.width * 0.45, 23),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      chip,
      Paint()..color = palette.background.withAlpha(235),
    );
    canvas.drawRRect(
      chip,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _alpha(palette.xColor, 0.55)
        ..strokeWidth = 1,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: 'X  CONNECTS',
        style: TextStyle(
          color: palette.xColor,
          fontFamily: 'monospace',
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        size.width * 0.12 + (size.width * 0.45 - tp.width) / 2,
        -8 + (23 - tp.height) / 2,
      ),
    );
  }

  void _heroX(Canvas canvas, Offset c, double r, Color color) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawLine(c + Offset(-r, -r), c + Offset(r, r), p);
    canvas.drawLine(c + Offset(r, -r), c + Offset(-r, r), p);
    final core = Paint()
      ..color = Color.lerp(color, Colors.white, 0.35)!
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(c + Offset(-r, -r), c + Offset(r, r), core);
    canvas.drawLine(c + Offset(r, -r), c + Offset(-r, r), core);
  }

  void _heroO(Canvas canvas, Offset c, double r, Color color) {
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = Color.lerp(color, Colors.white, 0.35)!,
    );
  }

  @override
  bool shouldRepaint(covariant HeroBoardPainter oldDelegate) =>
      oldDelegate.palette != palette;
}

// ============================================================================
//  GAME SCREEN
// ============================================================================

enum _GamePhase { playing, finished }

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.settings,
    required this.scoreboard,
  });

  final XoSettings settings;
  final XoScoreboard scoreboard;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  late List<XoMark?> _board;
  XoMark _turn = XoMark.x;
  _GamePhase _phase = _GamePhase.playing;
  XoOutcome? _outcome;
  List<int>? _winLine;
  bool _aiThinking = false;
  bool _isAiOpponent = false;
  int _lastPlaced = -1;
  int _moveSerial = 0;
  int _turnBudget = 0;
  double _remaining = 0;
  Timer? _timer;
  Timer? _aiTimer;
  final math.Random _random = math.Random();

  late final AnimationController _symbolController;
  late final AnimationController _resultController;
  late final AnimationController _shakeController;
  late final AnimationController _particleController;

  XoSettings get settings => widget.settings;
  XoScoreboard get scoreboard => widget.scoreboard;
  XoPalette get palette => settings.palette;
  int get dim => settings.dimension;
  bool get _isHumanTurn =>
      _phase == _GamePhase.playing && !(_isAiOpponent && _turn == XoMark.o);
  bool get _isDefeat => _isAiOpponent && _outcome == XoOutcome.oWin;
  bool get _showConfetti =>
      _outcome != null && _outcome != XoOutcome.draw && !_isDefeat;

  @override
  void initState() {
    super.initState();
    _symbolController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _resultController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    );
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 640),
    );
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _prepareRound();
  }

  void _prepareRound() {
    _timer?.cancel();
    _aiTimer?.cancel();
    _board = List<XoMark?>.filled(dim * dim, null);
    _turn = XoMark.x;
    _phase = _GamePhase.playing;
    _outcome = null;
    _winLine = null;
    _aiThinking = false;
    _isAiOpponent = settings.isAi;
    _lastPlaced = -1;
    _moveSerial = 0;
    _turnBudget = settings.blitzSeconds;
    _remaining = _turnBudget.toDouble();
    _symbolController.value = 1;
    _resultController.value = 0;
    _shakeController.value = 0;
    _particleController.value = 0;
    _beginTurnTimer();
  }

  void _beginTurnTimer() {
    _timer?.cancel();
    _remaining = _turnBudget.toDouble();
    if (!settings.blitzEnabled || _phase != _GamePhase.playing) return;
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || _phase != _GamePhase.playing) {
        _timer?.cancel();
        return;
      }
      setState(() {
        _remaining = math.max(0.0, _remaining - 0.05);
      });
      if (_remaining <= 0.0001) {
        _timer?.cancel();
        _onTimeout();
      }
    });
  }

  void _onTimeout() {
    if (_phase != _GamePhase.playing) return;
    final empties = _emptyCells();
    if (empties.isEmpty) return;
    // Running out of time forfeits the turn: the clock picks a random tile.
    final cell = empties[_random.nextInt(empties.length)];
    _placeMark(cell);
  }

  List<int> _emptyCells() => <int>[
        for (var i = 0; i < _board.length; i++)
          if (_board[i] == null) i,
      ];

  void _onCellTap(int index) {
    if (!_isHumanTurn || _aiThinking) return;
    if (_board[index] != null) return;
    if (settings.haptics) HapticFeedback.lightImpact();
    _placeMark(index);
  }

  void _placeMark(int index) {
    if (_phase != _GamePhase.playing || _board[index] != null) return;
    _timer?.cancel();
    _aiTimer?.cancel();
    final mark = _turn;

    setState(() {
      _board[index] = mark;
      _lastPlaced = index;
      _moveSerial++;
      _aiThinking = false;
    });
    // Only the newest symbol is animated; earlier strokes stay complete.
    _symbolController.forward(from: 0);

    final line = XoRules.winningLine(_board, dim);
    if (line != null) {
      _finishGame(mark == XoMark.x ? XoOutcome.xWin : XoOutcome.oWin, line);
      return;
    }
    if (XoRules.isFull(_board)) {
      _finishGame(XoOutcome.draw, null);
      return;
    }

    setState(() {
      _turn = _turn.other;
      _remaining = _turnBudget.toDouble();
    });
    _beginTurnTimer();
    if (_isAiOpponent && _turn == XoMark.o) _scheduleAiMove();
  }

  void _scheduleAiMove() {
    setState(() => _aiThinking = true);
    final serialAtSchedule = _moveSerial;
    _aiTimer?.cancel();
    _aiTimer = Timer(
      Duration(milliseconds: dim == 3 ? 420 : 520),
      () {
        if (!mounted ||
            _phase != _GamePhase.playing ||
            serialAtSchedule != _moveSerial) {
          return;
        }
        final cell = XoAiEngine.chooseMove(
          board: List<XoMark?>.of(_board),
          dimension: dim,
          difficulty: settings.difficulty,
          aiMark: XoMark.o,
          humanMark: XoMark.x,
          random: _random,
        );
        if (!mounted || cell == null || _phase != _GamePhase.playing) return;
        _placeMark(cell);
      },
    );
  }

  void _finishGame(XoOutcome outcome, List<int>? line) {
    _timer?.cancel();
    _aiTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _phase = _GamePhase.finished;
      _outcome = outcome;
      _winLine = line;
      _aiThinking = false;
    });
    scoreboard.record(outcome);
    if (settings.haptics) HapticFeedback.heavyImpact();

    final defeat = _isAiOpponent && outcome == XoOutcome.oWin;
    final celebration = outcome != XoOutcome.draw && !defeat;
    if (defeat) {
      _shakeController.forward(from: 0);
    } else if (celebration) {
      _particleController.forward(from: 0);
    }
    _resultController.forward(from: 0);
  }

  void _rematch() {
    if (settings.haptics) HapticFeedback.lightImpact();
    setState(_prepareRound);
  }

  Future<void> _openQuickSettings() async {
    if (_phase == _GamePhase.playing) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Finish this round to tweak the match setup.'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: palette.backgroundAlt,
            duration: const Duration(milliseconds: 1800),
          ),
        );
      return;
    }
    final changed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _QuickSettingsSheet(settings: settings),
    );
    if (changed == true && mounted) _rematch();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _aiTimer?.cancel();
    _symbolController.dispose();
    _resultController.dispose();
    _shakeController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  String get _headline {
    final o = _outcome;
    if (o == null) return '';
    if (o == XoOutcome.draw) return "It's a Draw!";
    if (_isAiOpponent) {
      return o == XoOutcome.xWin ? 'You Win!' : 'You Lost!';
    }
    return o == XoOutcome.xWin ? 'X Takes the Grid!' : 'O Takes the Grid!';
  }

  String get _subline {
    final o = _outcome;
    if (o == null) return '';
    if (o == XoOutcome.draw) return 'Perfectly balanced. Nobody blinked.';
    if (_isAiOpponent) {
      return o == XoOutcome.xWin
          ? 'You cracked the ${settings.difficulty.label.toLowerCase()} AI.'
          : 'The machine saw it first. Run it back?';
    }
    return '${o.mark!.label} connected ${settings.winLength} in a row.';
  }

  Color get _headlineColor {
    final o = _outcome;
    if (o == XoOutcome.draw) return palette.text;
    if (o == XoOutcome.xWin) return palette.xColor;
    return palette.oColor;
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Scaffold(
      body: CyberBackground(
        palette: p,
        child: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              child: Column(
                children: [
                  _buildTopBar(p),
                  Expanded(child: _buildShakeWrapper(p, _buildBody(p))),
                  _buildFooter(p),
                ],
              ),
            ),
            if (_showConfetti)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _particleController,
                    builder: (context, _) {
                      if (_particleController.value >= 1) {
                        return const SizedBox.shrink();
                      }
                      return CustomPaint(
                        key: const Key('celebration-particles'),
                        painter: ConfettiPainter(
                          progress: _particleController.value,
                          palette: p,
                          seed: dim * 31 + 7,
                        ),
                      );
                    },
                  ),
                ),
              ),
            if (_isDefeat)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _resultController,
                    builder: (context, _) {
                      final t = Curves.easeOut.transform(
                        _resultController.value.clamp(0.0, 1.0),
                      );
                      return CustomPaint(
                        key: const Key('defeat-vignette'),
                        painter: DefeatVignettePainter(
                          palette: p,
                          intensity: t,
                        ),
                      );
                    },
                  ),
                ),
              ),
            if (_outcome != null) _buildResultOverlay(p),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(XoPalette p) {
    final subtitle =
        '${_isAiOpponent ? 'VS AI · ${settings.difficulty.label}' : 'LOCAL 2P'}  ·  ${dim}x$dim';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: Row(
        children: [
          _RoundIcon(
            key: const Key('back-button'),
            icon: Icons.arrow_back_rounded,
            palette: p,
            tooltip: 'Back to menu',
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NEON GRID XO',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                Text(
                  subtitle.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 9,
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _RoundIcon(
            key: const Key('game-settings'),
            icon: Icons.tune_rounded,
            palette: p,
            tooltip: 'Match settings',
            onTap: _openQuickSettings,
          ),
          const SizedBox(width: 6),
          SignatureBadge(palette: p, compact: true),
        ],
      ),
    );
  }

  Widget _buildShakeWrapper(XoPalette p, Widget child) {
    return AnimatedBuilder(
      animation: _shakeController,
      child: child,
      builder: (context, child) {
        final t = _shakeController.value.clamp(0.0, 1.0);
        // Damped horizontal sine shake.
        final dx = math.sin(t * math.pi * 9) * 18 * math.pow(1 - t, 1.6);
        return Transform.translate(
            offset: Offset(dx.toDouble(), 0), child: child);
      },
    );
  }

  Widget _buildFooter(XoPalette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.layers_rounded, size: 11, color: _alpha(p.text, 0.3)),
          const SizedBox(width: 5),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Made by Team 2  ·  NEON GRID XO',
                key: const Key('signature-footer'),
                style: TextStyle(
                  color: _alpha(p.text, 0.4),
                  fontSize: 9,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(XoPalette p) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final reserved = settings.blitzEnabled ? 190.0 : 156.0;
        final maxByWidth = constraints.maxWidth - 28;
        final maxByHeight = constraints.maxHeight - reserved;
        final side = math.max(
          96.0,
          math.min(math.min(maxByWidth, math.max(190.0, maxByHeight)), 560.0),
        );
        final compact = side < 330;
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: _buildStatusPill(p, compact),
                  ),
                  SizedBox(height: compact ? 7 : 9),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: _buildHud(p),
                  ),
                  SizedBox(height: compact ? 7 : 9),
                  if (settings.blitzEnabled) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: _buildTimerBar(p),
                    ),
                    SizedBox(height: compact ? 7 : 9),
                  ],
                  _buildBoard(p, side),
                  SizedBox(height: compact ? 6 : 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Text(
                      _hintText,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.muted,
                        fontSize: compact ? 10 : 10.5,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String get _hintText {
    if (_phase == _GamePhase.finished) {
      return _isDefeat
          ? 'Shake it off. Hit Rematch and take the rematch.'
          : 'Rematch to keep the streak alive.';
    }
    if (_aiThinking) return 'Scanning every branch…';
    if (settings.blitzEnabled) {
      return '${settings.blitzSeconds}s per turn · timeout plays a random tile.';
    }
    if (_isAiOpponent)
      return 'You are X · Tap an open tile to place your mark.';
    return 'Local duel · X and O take turns on this device.';
  }

  Widget _buildStatusPill(XoPalette p, bool compact) {
    final turnColor = _turn == XoMark.x ? p.xColor : p.oColor;
    String label;
    if (_phase == _GamePhase.finished) {
      label = 'ROUND COMPLETE';
    } else if (_aiThinking) {
      label = 'AI IS CALCULATING';
    } else if (_isAiOpponent) {
      label = 'YOUR MOVE  ·  X';
    } else {
      label = 'PLAYER ${_turn.label}  ·  YOUR MOVE';
    }
    return Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 8 : 10,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: _alpha(turnColor, 0.11),
          border: Border.all(color: _alpha(turnColor, 0.42)),
          boxShadow: [
            BoxShadow(color: _alpha(turnColor, 0.16), blurRadius: 18),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_aiThinking && _phase == _GamePhase.playing)
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: turnColor,
                ),
              )
            else
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _outcome == null ? turnColor : _headlineColor,
                  boxShadow: [
                    BoxShadow(
                      color: _outcome == null ? turnColor : _headlineColor,
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                key: const Key('turn-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.text,
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHud(XoPalette p) {
    final streakMark = scoreboard.streakOwner;
    final streakColor = streakMark == XoMark.x
        ? p.xColor
        : streakMark == XoMark.o
            ? p.oColor
            : p.muted;
    final streakValue =
        streakMark == null ? '—' : '${streakMark.label} × ${scoreboard.streak}';
    return Row(
      children: [
        Expanded(
          child: _HudTile(
            label: 'X WINS',
            value: '${scoreboard.xWins}',
            color: p.xColor,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _HudTile(
            label: 'O WINS',
            value: '${scoreboard.oWins}',
            color: p.oColor,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _HudTile(
            label: 'DRAWS',
            value: '${scoreboard.draws}',
            color: p.text,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 1,
          child: _HudTile(
            label: 'STREAK',
            value: streakValue,
            color: streakColor,
            key: const Key('hud-streak'),
          ),
        ),
      ],
    );
  }

  Widget _buildTimerBar(XoPalette p) {
    final turnColor = _turn == XoMark.x ? p.xColor : p.oColor;
    final urgent = _remaining <= 2.0;
    final color = urgent ? p.danger : turnColor;
    final fraction = _turnBudget <= 0
        ? 0.0
        : (_remaining / _turnBudget).clamp(0.0, 1.0).toDouble();
    return Row(
      key: const Key('turn-timer'),
      children: [
        Icon(Icons.timer_outlined, color: color, size: 17),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: _alpha(Colors.white, 0.08)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: fraction,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          gradient: LinearGradient(
                            colors: [
                              color,
                              Color.lerp(color, Colors.white, 0.45)!
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(color: _alpha(color, 0.7), blurRadius: 9),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 42,
          child: Text(
            '${_remaining.toStringAsFixed(1)}s',
            key: const Key('timer-text'),
            textAlign: TextAlign.right,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBoard(XoPalette p, double side) {
    final pad = side * 0.035;
    final latestIndex = _lastPlaced;
    return AnimatedBuilder(
      animation: _resultController,
      builder: (context, child) {
        Color glowColor;
        double glowStrength;
        if (_outcome == null) {
          glowColor = _turn == XoMark.x ? p.xColor : p.oColor;
          glowStrength = 0.16;
        } else if (_outcome == XoOutcome.draw) {
          glowColor = p.accent;
          glowStrength = 0.24;
        } else {
          glowColor = _isDefeat ? p.danger : _headlineColor;
          final wave =
              0.5 + 0.5 * math.sin(_resultController.value * math.pi * 8);
          glowStrength = 0.34 + 0.16 * wave;
        }
        return Container(
          width: side,
          height: side,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: _alpha(glowColor, glowStrength),
                blurRadius: 44,
                spreadRadius: 2,
              ),
            ],
          ),
          child: child,
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          GlassCard(
            palette: p,
            padding: EdgeInsets.all(pad),
            radius: 28,
            glow: _outcome == null ? 0 : 0.8,
            borderColor: _outcome != null && _outcome != XoOutcome.draw
                ? _alpha(_isDefeat ? p.danger : _headlineColor, 0.65)
                : null,
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _symbolController,
                _resultController,
              ]),
              builder: (context, _) {
                return CustomPaint(
                  key: const Key('xo-board'),
                  painter: BoardPainter(
                    board: List<XoMark?>.of(_board),
                    dimension: dim,
                    palette: p,
                    progress: _symbolController.value,
                    latestIndex: latestIndex,
                    winningLine: _winLine,
                    resultProgress: _resultController.value,
                    drawPulse: _outcome == XoOutcome.draw,
                    pulseTime: _resultController.value,
                  ),
                );
              },
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_isHumanTurn || _aiThinking,
              child: Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  children: [
                    for (var row = 0; row < dim; row++)
                      Expanded(
                        child: Row(
                          children: [
                            for (var col = 0; col < dim; col++)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  label: 'Cell ${row * dim + col + 1}',
                                  child: GestureDetector(
                                    key: Key('cell-${row * dim + col}'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _onCellTap(row * dim + col),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultOverlay(XoPalette p) {
    final o = _outcome!;
    final isLoss = _isAiOpponent && o == XoOutcome.oWin;
    final isDraw = o == XoOutcome.draw;
    final panelColor = isLoss ? p.danger : _headlineColor;
    final kicker = isDraw
        ? 'DEAD EVEN'
        : isLoss
            ? 'DEFEAT'
            : 'VICTORY';
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _resultController,
        builder: (context, _) {
          final raw = _resultController.value.clamp(0.0, 1.0).toDouble();
          final fade = ((raw - 0.26) / 0.28).clamp(0.0, 1.0).toDouble();
          final cardT = ((raw - 0.3) / 0.62).clamp(0.0, 1.0).toDouble();
          final eased =
              Curves.easeOutBack.transform(cardT).clamp(0.0, 1.08).toDouble();
          return IgnorePointer(
            ignoring: fade < 0.75,
            child: Opacity(
              opacity: Curves.easeOut.transform(fade),
              child: ColoredBox(
                color: _alpha(p.background, 0.72),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Transform.scale(
                      scale: 0.84 + 0.16 * eased,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 380),
                        child: GlassCard(
                          palette: p,
                          borderColor: _alpha(panelColor, 0.7),
                          glow: 0.8,
                          padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                          child: Stack(
                            alignment: Alignment.topRight,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 60,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _alpha(panelColor, 0.14),
                                      border: Border.all(
                                        color: _alpha(panelColor, 0.65),
                                        width: 1.4,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: _alpha(panelColor, 0.35),
                                          blurRadius: 26,
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      isDraw
                                          ? Icons.balance_rounded
                                          : isLoss
                                              ? Icons.heart_broken_rounded
                                              : Icons.emoji_events_rounded,
                                      color: panelColor,
                                      size: 29,
                                    ),
                                  ),
                                  const SizedBox(height: 13),
                                  Text(
                                    kicker,
                                    style: TextStyle(
                                      color: panelColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 2.6,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _headline,
                                      key: const Key('result-title'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: panelColor,
                                        fontSize: 29,
                                        height: 1.05,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.8,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 9),
                                  Text(
                                    _subline,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: p.muted,
                                      fontSize: 12.5,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _alpha(Colors.white, 0.035),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: _alpha(Colors.white, 0.09),
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'X ${scoreboard.xWins}   ·   O ${scoreboard.oWins}   ·   DRAWS ${scoreboard.draws}',
                                        style: TextStyle(
                                          color: _alpha(p.text, 0.8),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.7,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 17),
                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: NeonButton(
                                          key: const Key('rematch-button'),
                                          label: 'REMATCH',
                                          icon: Icons.replay_rounded,
                                          palette: p,
                                          onPressed: _rematch,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        flex: 2,
                                        child: NeonButton(
                                          key: const Key('menu-button'),
                                          label: 'MENU',
                                          icon: Icons.grid_view_rounded,
                                          palette: p,
                                          primary: false,
                                          onPressed: () =>
                                              Navigator.of(context).maybePop(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Positioned(
                                top: 0,
                                right: 0,
                                child: _RoundIcon(
                                  key: const Key('result-settings'),
                                  icon: Icons.tune_rounded,
                                  palette: p,
                                  tooltip: 'Match settings',
                                  onTap: _openQuickSettings,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HudTile extends StatelessWidget {
  const _HudTile({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: _alpha(color, 0.075),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _alpha(color, 0.24)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 15,
                height: 1.0,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: _alpha(Colors.white, 0.52),
                fontSize: 7.8,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    super.key,
    required this.icon,
    required this.palette,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final XoPalette palette;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _alpha(Colors.white, 0.055),
              border: Border.all(color: _alpha(Colors.white, 0.14)),
            ),
            child: Icon(icon, color: palette.text, size: 18),
          ),
        ),
      ),
    );
  }
}

class _QuickSettingsSheet extends StatefulWidget {
  const _QuickSettingsSheet({required this.settings});
  final XoSettings settings;

  @override
  State<_QuickSettingsSheet> createState() => _QuickSettingsSheetState();
}

class _QuickSettingsSheetState extends State<_QuickSettingsSheet> {
  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final p = s.palette;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          12,
          12,
          12 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: GlassCard(
          palette: p,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionTitle(
                  kicker: 'Quick settings',
                  title: 'Tune the next round',
                  palette: p,
                ),
                const SizedBox(height: 4),
                Text(
                  'Changes apply when you start a fresh match.',
                  style: TextStyle(color: p.muted, fontSize: 10.5),
                ),
                if (s.isAi) ...[
                  const SizedBox(height: 13),
                  Text(
                    'AI DIFFICULTY',
                    style: TextStyle(
                      color: p.xColor,
                      fontSize: 9.5,
                      letterSpacing: 1.6,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final level in XoDifficulty.values)
                        ChoiceChipX(
                          label: level.label,
                          selected: s.difficulty == level,
                          palette: p,
                          expand: false,
                          onTap: () {
                            setState(() => s.setDifficulty(level));
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 13),
                Text(
                  'BOARD SIZE',
                  style: TextStyle(
                    color: p.xColor,
                    fontSize: 9.5,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    for (final size in const [3, 4]) ...[
                      Expanded(
                        child: ChoiceChipX(
                          label:
                              size == 3 ? '3 x 3  Classic' : '4 x 4  Extended',
                          selected: s.dimension == size,
                          palette: p,
                          onTap: () {
                            setState(() => s.setDimension(size));
                          },
                        ),
                      ),
                      if (size == 3) const SizedBox(width: 7),
                    ],
                  ],
                ),
                const SizedBox(height: 13),
                Text(
                  'BLITZ TIMER',
                  style: TextStyle(
                    color: p.xColor,
                    fontSize: 9.5,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    for (final seconds in const [0, 5, 10]) ...[
                      Expanded(
                        child: ChoiceChipX(
                          label: seconds == 0 ? 'Off' : '$seconds sec',
                          selected: s.blitzSeconds == seconds,
                          palette: p,
                          onTap: () {
                            setState(() => s.setBlitzSeconds(seconds));
                          },
                        ),
                      ),
                      if (seconds != 10) const SizedBox(width: 7),
                    ],
                  ],
                ),
                const SizedBox(height: 13),
                Text(
                  'NEON PALETTE',
                  style: TextStyle(
                    color: p.xColor,
                    fontSize: 9.5,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (var i = 0; i < xoPalettes.length; i++)
                      ChoiceChipX(
                        label: xoPalettes[i].name,
                        selected: s.paletteIndex == i,
                        palette: p,
                        expand: false,
                        onTap: () {
                          setState(() => s.setPaletteIndex(i));
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Haptic feedback',
                        style: TextStyle(
                          color: p.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Switch(
                      value: s.haptics,
                      activeThumbColor: p.xColor,
                      activeTrackColor: _alpha(p.xColor, 0.35),
                      inactiveThumbColor: p.muted,
                      inactiveTrackColor: _alpha(Colors.white, 0.08),
                      onChanged: (value) => setState(() => s.setHaptics(value)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                NeonButton(
                  key: const Key('apply-restart'),
                  label: 'APPLY & RESTART',
                  icon: Icons.check_rounded,
                  palette: p,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
//  CUSTOM PAINTERS
// ============================================================================

class BoardPainter extends CustomPainter {
  BoardPainter({
    required this.board,
    required this.dimension,
    required this.palette,
    required this.progress,
    required this.latestIndex,
    required this.winningLine,
    required this.resultProgress,
    required this.drawPulse,
    required this.pulseTime,
  });

  final List<XoMark?> board;
  final int dimension;
  final XoPalette palette;
  final double progress;
  final int latestIndex;
  final List<int>? winningLine;
  final double resultProgress;
  final bool drawPulse;
  final double pulseTime;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final inner = math.min(size.width, size.height);
    final start = Offset((size.width - inner) / 2, (size.height - inner) / 2);
    final cell = inner / dimension;

    // Glass grid lines.
    final gridGlow = Paint()
      ..color = _alpha(palette.xColor, 0.11)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
    final grid = Paint()
      ..color = _alpha(palette.text, 0.24)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < dimension; i++) {
      final d = i * cell;
      final vFrom = start + Offset(d, cell * 0.07);
      final vTo = start + Offset(d, inner - cell * 0.07);
      final hFrom = start + Offset(cell * 0.07, d);
      final hTo = start + Offset(inner - cell * 0.07, d);
      canvas.drawLine(vFrom, vTo, gridGlow);
      canvas.drawLine(vFrom, vTo, grid);
      canvas.drawLine(hFrom, hTo, gridGlow);
      canvas.drawLine(hFrom, hTo, grid);
    }

    final resultT = resultProgress.clamp(0.0, 1.0).toDouble();
    final pulseIn = (resultT / 0.1).clamp(0.0, 1.0).toDouble();
    final envelope = (1 - resultT).clamp(0.0, 1.0).toDouble();

    for (var i = 0; i < board.length; i++) {
      final mark = board[i];
      if (mark == null) continue;
      final row = i ~/ dimension;
      final col = i % dimension;
      final rect = Rect.fromLTWH(
        start.dx + col * cell + cell * 0.06,
        start.dy + row * cell + cell * 0.06,
        cell * 0.88,
        cell * 0.88,
      );
      final color = mark == XoMark.x ? palette.xColor : palette.oColor;
      final isWinner = winningLine?.contains(i) ?? false;
      final won = isWinner && resultT > 0;

      double scale = 1.0;
      if (won) {
        final wave = math.sin(resultT * math.pi * 8) * envelope;
        scale = 1 + 0.075 * wave;
      } else if (drawPulse) {
        final wave =
            math.sin(resultT * math.pi * 8 - i * 0.55) * envelope * pulseIn;
        scale = 1 + 0.04 * wave;
      }

      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.scale(scale);
      canvas.translate(-rect.center.dx, -rect.center.dy);

      if (drawPulse) {
        final wash = ((0.5 + 0.5 * math.sin(resultT * math.pi * 8 - i * 0.4)) *
                envelope *
                pulseIn)
            .clamp(0.0, 1.0)
            .toDouble();
        final washRect = RRect.fromRectAndRadius(
          rect.deflate(cell * 0.015),
          Radius.circular(cell * 0.18),
        );
        canvas.drawRRect(
          washRect,
          Paint()
            ..color = _alpha(palette.text, 0.09 * wash)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.04),
        );
        canvas.drawRRect(
          washRect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = _alpha(palette.accent, 0.3 * wash),
        );
      }

      if (won) {
        final beat = 0.5 + 0.5 * math.sin(resultT * math.pi * 8);
        final rr = RRect.fromRectAndRadius(
          rect.inflate(cell * 0.01),
          Radius.circular(cell * 0.18),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..color = _alpha(color, (0.12 + 0.11 * beat).clamp(0.0, 1.0))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.1),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = _alpha(color, 0.5 + 0.3 * beat),
        );
      }

      final drawT =
          i == latestIndex ? progress.clamp(0.0, 1.0).toDouble() : 1.0;
      if (drawT > 0) {
        if (mark == XoMark.x) {
          _drawX(canvas, rect, color, cell, drawT, scale);
        } else {
          _drawO(canvas, rect, color, cell, drawT, scale);
        }
      }
      canvas.restore();
    }

    final line = winningLine;
    if (line != null && line.length >= 2) {
      final laserT = Curves.easeOutCubic
          .transform((resultT / 0.48).clamp(0.0, 1.0).toDouble())
          .clamp(0.0, 1.0)
          .toDouble();
      if (laserT > 0) _drawLaser(canvas, line, start, cell, laserT);
    }
  }

  void _drawX(
    Canvas canvas,
    Rect rect,
    Color color,
    double cell,
    double t,
    double scale,
  ) {
    final c = rect.center;
    final radius = rect.width * 0.25;
    final stroke = cell * 0.092;
    final firstT = (t / 0.5).clamp(0.0, 1.0).toDouble();
    final secondT = ((t - 0.5) / 0.5).clamp(0.0, 1.0).toDouble();

    final topLeft = c + Offset(-radius, -radius);
    final bottomRight = c + Offset(radius, radius);
    final topRight = c + Offset(radius, -radius);
    final bottomLeft = c + Offset(-radius, radius);

    if (firstT > 0) {
      final tip = Offset.lerp(topLeft, bottomRight, firstT)!;
      final glow = Paint()
        ..color = _alpha(color, 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.75
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.85);
      canvas.drawLine(topLeft, tip, glow);
      final core = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(topLeft, tip, core);
      final highlight = Paint()
        ..color = _alpha(Colors.white, 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.24
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(topLeft, tip, highlight);
    }
    if (secondT > 0) {
      final tip = Offset.lerp(topRight, bottomLeft, secondT)!;
      final glow = Paint()
        ..color = _alpha(color, 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.75
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.85);
      canvas.drawLine(topRight, tip, glow);
      final core = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(topRight, tip, core);
      final highlight = Paint()
        ..color = _alpha(Colors.white, 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.24
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(topRight, tip, highlight);
    }
    if (t < 1) {
      final tip = secondT > 0
          ? Offset.lerp(topRight, bottomLeft, secondT)!
          : Offset.lerp(topLeft, bottomRight, firstT)!;
      canvas.drawCircle(
        tip,
        stroke * 0.72,
        Paint()
          ..color = _alpha(Colors.white, 0.95)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.6),
      );
    }
  }

  void _drawO(
    Canvas canvas,
    Rect rect,
    Color color,
    double cell,
    double t,
    double scale,
  ) {
    final c = rect.center;
    final radius = rect.width * 0.255;
    final stroke = cell * 0.092;
    final oval = Rect.fromCircle(center: c, radius: radius);
    final sweep = 2 * math.pi * t;
    const startAngle = -math.pi / 2;

    final glow = Paint()
      ..color = _alpha(color, 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 1.75
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.85);
    canvas.drawArc(oval, startAngle, sweep, false, glow);

    final core = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(oval, startAngle, sweep, false, core);

    final highlight = Paint()
      ..color = _alpha(Colors.white, 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.24
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      oval,
      startAngle + math.pi * 0.55,
      sweep * 0.35,
      false,
      highlight,
    );

    if (t < 1) {
      final angle = startAngle + sweep;
      final tip = c + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawCircle(
        tip,
        stroke * 0.72,
        Paint()
          ..color = _alpha(Colors.white, 0.95)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.6),
      );
    }
  }

  void _drawLaser(
    Canvas canvas,
    List<int> line,
    Offset start,
    double cell,
    double t,
  ) {
    Offset centerOf(int index) {
      final row = index ~/ dimension;
      final col = index % dimension;
      return start + Offset((col + 0.5) * cell, (row + 0.5) * cell);
    }

    final a = centerOf(line.first);
    final b = centerOf(line.last);
    final delta = b - a;
    final distance = delta.distance;
    if (distance <= 0.001) return;
    final unit = delta / distance;
    final extend = cell * 0.27;

    final rawFrom = a - unit * extend;
    final rawTo = b + unit * extend;
    final to = Offset.lerp(rawFrom, rawTo, t)!;

    final winner = board[line.first];
    final color = winner == XoMark.o ? palette.oColor : palette.xColor;
    final pulse = 0.85 + 0.15 * math.sin(t * math.pi * 6);

    final outerGlow = Paint()
      ..color = _alpha(color, 0.55 * pulse)
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.2
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.095);
    canvas.drawLine(rawFrom, to, outerGlow);

    final innerGlow = Paint()
      ..color = _alpha(Color.lerp(color, Colors.white, 0.55)!, 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.075
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.025);
    canvas.drawLine(rawFrom, to, innerGlow);

    final core = Paint()
      ..color = _alpha(Colors.white, 0.97)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, cell * 0.034)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(rawFrom, to, core);

    // Bright travelling tip.
    canvas.drawCircle(
      to,
      cell * 0.09,
      Paint()
        ..color = _alpha(color, 0.85)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.055),
    );
    canvas.drawCircle(
      to,
      cell * 0.035,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant BoardPainter oldDelegate) => true;
}

class ConfettiPainter extends CustomPainter {
  ConfettiPainter({
    required this.progress,
    required this.palette,
    required this.seed,
  });

  final double progress;
  final XoPalette palette;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final p = progress.clamp(0.0, 1.0).toDouble();
    if (p <= 0 || p >= 1) return;

    final scale = (size.shortestSide / 500).clamp(0.75, 1.55).toDouble();
    final center = Offset(size.width * 0.5, size.height * 0.36);

    // Two expanding shockwave rings open the celebration.
    if (p < 0.34) {
      final ringT = Curves.easeOutCubic.transform(p / 0.34).toDouble();
      for (var i = 0; i < 2; i++) {
        final radius =
            (0.1 + 0.55 * ringT) * size.shortestSide + i * 22 * ringT;
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (3.5 - i * 1.2) * (1 - ringT) + 0.8
            ..color = _alpha(
              i == 0 ? palette.xColor : palette.oColor,
              0.5 * (1 - ringT),
            )
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * scale),
        );
      }
    }

    final rng = math.Random(seed);
    final colors = [
      palette.xColor,
      palette.oColor,
      palette.accent,
      Colors.white,
    ];
    final origins = <Offset>[
      Offset(size.width * 0.5, size.height * 0.38),
      Offset(size.width * 0.06, size.height * 0.2),
      Offset(size.width * 0.94, size.height * 0.2),
    ];

    for (var i = 0; i < 112; i++) {
      final origin = origins[i % origins.length];
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * math.pi * 1.6;
      final speed = (95 + rng.nextDouble() * 265) * scale;
      final drift = (rng.nextDouble() - 0.5) * 270 * scale;
      final life = 0.6 + rng.nextDouble() * 0.4;
      final aspect = 0.4 + rng.nextDouble() * 0.9;
      final baseSize = (3.2 + rng.nextDouble() * 5.2) * scale;
      final spin = (rng.nextDouble() - 0.5) * 16;
      final angleOffset = rng.nextDouble() * math.pi;
      final shape = rng.nextInt(4);
      final color = colors[i % colors.length];

      final lt = (p / life).clamp(0.0, 1.0).toDouble();
      if (lt <= 0) continue;
      final ease = Curves.easeOutCubic.transform(lt).toDouble();
      final x = origin.dx + math.cos(angle) * speed * ease + drift * lt;
      final y = origin.dy +
          math.sin(angle) * speed * ease +
          0.56 * size.height * lt * lt;
      final twinkle = (0.62 + 0.38 * math.cos(lt * 22 + angleOffset).abs());
      final alpha =
          ((1 - math.pow(lt, 2.2)) * twinkle).clamp(0.0, 1.0).toDouble();
      if (alpha <= 0.01) continue;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angleOffset + spin * lt);
      final paint = Paint()..color = _alpha(color, alpha);
      if (shape == 0) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, 2.4 * scale);
        canvas.drawCircle(Offset.zero, baseSize * 0.58, paint);
      } else if (shape == 1) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: baseSize * 2.7,
              height: baseSize * aspect,
            ),
            Radius.circular(baseSize * 0.3),
          ),
          paint,
        );
      } else if (shape == 2) {
        final path = Path()
          ..moveTo(-baseSize, baseSize * 0.72)
          ..lineTo(baseSize * 1.15, 0)
          ..lineTo(-baseSize, -baseSize * 0.72)
          ..close();
        canvas.drawPath(path, paint);
      } else {
        final path = Path()
          ..moveTo(0, -baseSize)
          ..lineTo(baseSize * 0.78, 0)
          ..lineTo(0, baseSize)
          ..lineTo(-baseSize * 0.78, 0)
          ..close();
        canvas.drawPath(path, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.palette != palette ||
      oldDelegate.seed != seed;
}

class DefeatVignettePainter extends CustomPainter {
  const DefeatVignettePainter({
    required this.palette,
    required this.intensity,
  });

  final XoPalette palette;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = intensity.clamp(0.0, 1.0).toDouble();
    if (t <= 0) return;
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius =
        math.sqrt(size.width * size.width + size.height * size.height) * 0.62;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            _alpha(palette.danger, 0.08 * t),
            _alpha(palette.danger, 0.48 * t),
          ],
          stops: const [0.34, 0.7, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );

    // Thin crimson light leaks on the top and bottom edges.
    final edge = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          _alpha(palette.danger, 0.38 * t),
          Colors.transparent,
          Colors.transparent,
          _alpha(palette.danger, 0.32 * t),
        ],
        stops: const [0.0, 0.08, 0.92, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, edge);
  }

  @override
  bool shouldRepaint(covariant DefeatVignettePainter oldDelegate) =>
      oldDelegate.intensity != intensity || oldDelegate.palette != palette;
}
