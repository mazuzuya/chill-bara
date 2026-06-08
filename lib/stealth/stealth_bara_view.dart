import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:async';
import 'dart:math';

// ==========================================
// CORE DATA MODELS & ENUMS
// ==========================================
enum Direction { up, right, down, left }

enum CommandType { forward, turnLeft, turnRight, wait }

enum EnemyType { duck, croc }

class Position {
  int x, y;
  Position(this.x, this.y);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Position && x == other.x && y == other.y;

  @override
  int get hashCode => x.hashCode ^ y.hashCode;
}

class Entity {
  Position position;
  Direction direction;

  Entity({required this.position, required this.direction});
}

class Enemy extends Entity {
  final EnemyType type;
  final String emoji;
  final List<CommandType> patrolRoute;
  int currentPatrolIndex;
  final int sightRange;

  Enemy({
    required super.position,
    required super.direction,
    required this.type,
    required this.emoji,
    required this.patrolRoute,
    this.currentPatrolIndex = 0,
    this.sightRange = 2,
  });

  Enemy clone() {
    return Enemy(
      position: Position(position.x, position.y),
      direction: direction,
      type: type,
      emoji: emoji,
      patrolRoute: List.from(patrolRoute),
      currentPatrolIndex: 0,
      sightRange: sightRange,
    );
  }

  CommandType getNextCommand() {
    if (patrolRoute.isEmpty) return CommandType.wait;
    CommandType cmd = patrolRoute[currentPatrolIndex];
    currentPatrolIndex = (currentPatrolIndex + 1) % patrolRoute.length;
    return cmd;
  }
}

class LevelConfig {
  final int level;
  final int cols;
  final int rows;
  final int maxCommands;
  final Position startPos;
  final Direction startDir;
  final Position goal;
  final List<Position> walls;
  final List<Enemy> enemies;

  LevelConfig({
    required this.level,
    required this.cols,
    required this.rows,
    required this.maxCommands,
    required this.startPos,
    required this.startDir,
    required this.goal,
    required this.walls,
    required this.enemies,
  });
}

// ==========================================
// PREMIUM AUDIO ENGINE (SINGLETON) + SINKRONISASI
// ==========================================
class GameAudio {
  static final GameAudio _instance = GameAudio._internal();
  factory GameAudio() => _instance;
  GameAudio._internal();

  final AudioPlayer _bgmPlayer = AudioPlayer();
  bool _isMuted = false; // Kalau Muted, berarti audio_enabled = false

  Future<void> init() async {
    // CEK LOCAL STORAGE UNTUK STATUS AUDIO
    final prefs = await SharedPreferences.getInstance();
    bool isAudioOn = prefs.getBool('audio_enabled') ?? true;
    _isMuted = !isAudioOn;

    await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
    await _bgmPlayer.setVolume(0.4);
  }

  // UPDATE TOGGLE MUTE (SINKRON KE SETTING SCREEN)
  Future<void> toggleMute() async {
    _isMuted = !_isMuted;

    // Simpan ke SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('audio_enabled', !_isMuted);

    if (_isMuted) {
      await _bgmPlayer.pause();
    } else {
      playBGM(); // Lanjut putar BGM
    }
  }

  bool get isMuted => _isMuted;

  Future<void> playBGM() async {
    if (_isMuted) return;
    if (_bgmPlayer.state != PlayerState.playing) {
      try {
        await _bgmPlayer.play(AssetSource('audio/stealth/bgm_suspense.mp3'));
      } catch (e) {
        debugPrint("BGM Stealth tidak ditemukan: $e");
      }
    }
  }

  Future<void> stopBGM() async {
    await _bgmPlayer.stop();
  }

  Future<void> playSFX(String fileName, {double volume = 1.0}) async {
    if (_isMuted) return;

    try {
      final player = AudioPlayer();
      await player.setVolume(volume);
      await player.play(AssetSource('audio/stealth/$fileName'));

      player.onPlayerComplete.listen((_) {
        player.dispose();
      });
    } catch (e) {
      debugPrint("SFX Stealth $fileName gagal dimainkan: $e");
    }
  }
}

// ==========================================
// MAIN GAME STATE
// ==========================================
class StealthGameScreen extends StatefulWidget {
  const StealthGameScreen({super.key});

  @override
  State<StealthGameScreen> createState() => _StealthGameScreenState();
}

class _StealthGameScreenState extends State<StealthGameScreen> {
  int level = 1;
  final int maxLevel = 50;
  int unlockedLevel = 1;
  // HIGHSCORE: Level tertinggi yang pernah dicapai
  int highScoreLevel = 1;

  bool isLoading = true;

  late LevelConfig currentConfig;
  late Entity player;
  late List<Enemy> enemies;

  List<CommandType> commandQueue = [];
  bool isPlaying = false;
  bool isGameOver = false;
  bool isVictory = false;
  int activeCommandIndex = -1;

  // Akses ke Audio Engine
  final GameAudio _audio = GameAudio();

  // --- PREMIUM COLOR PALETTE ---
  final Color bgDark = const Color(0xFF090D14);
  final Color panelColor = const Color(0xFF101623);
  final Color cyanGlow = const Color(0xFF00E5FF);
  final Color redGlow = const Color(0xFFFF3333);
  final Color crocColor = const Color(0xFF22C55E);
  final Color tileColor = const Color(0xFF141C2A);
  final Color textMuted = const Color(0xFF6B7A99);

  @override
  void initState() {
    super.initState();
    _initializeGame();
  }

  @override
  void dispose() {
    // Matikan musik saat keluar layar
    _audio.stopBGM();
    super.dispose();
  }

  Future<void> _initializeGame() async {
    // 1. Init Audio (Akan baca local storage di sini)
    await _audio.init();
    // 2. Load Progress & HighScore
    await _loadProgressAndHighScore();
    // 3. Play BGM
    _audio.playBGM();
  }

  Future<void> _loadProgressAndHighScore() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      unlockedLevel = prefs.getInt('stealth_unlocked_level') ?? 1;
      // MEMUAT HIGHSCORE
      highScoreLevel = prefs.getInt('stealth_highscore_level') ?? 1;

      // Keamanan: unlocked tidak boleh lebih kecil dari hs (jika reset progress)
      if (unlockedLevel < highScoreLevel) unlockedLevel = highScoreLevel;

      _loadLevel(unlockedLevel);
    });
  }

  Future<void> _saveProgress(int lvl) async {
    final prefs = await SharedPreferences.getInstance();
    // Save unlocked level (untuk continue)
    await prefs.setInt('stealth_unlocked_level', lvl);

    // LOGIKA MENYIMPAN HIGHSCORE
    if (lvl > highScoreLevel) {
      highScoreLevel = lvl;
      await prefs.setInt('stealth_highscore_level', highScoreLevel);
    }
  }

  // ==========================================
  // LEVEL DESIGNER ENGINE (COMPACT PARSER)
  // ==========================================

  final CommandType f = CommandType.forward;
  final CommandType l = CommandType.turnLeft;
  final CommandType r = CommandType.turnRight;
  final CommandType w = CommandType.wait;

  final Direction up = Direction.up;
  final Direction dn = Direction.down;
  final Direction lt = Direction.left;
  final Direction rt = Direction.right;

  LevelConfig _lvl(
    int id,
    int c,
    int rw,
    int cmd,
    int sx,
    int sy,
    int gx,
    int gy,
    List<int> wals,
    List<Enemy> en,
  ) {
    List<Position> walls = [];
    for (int i = 0; i < wals.length; i += 2) {
      walls.add(Position(wals[i], wals[i + 1]));
    }
    return LevelConfig(
      level: id,
      cols: c,
      rows: rw,
      maxCommands: cmd,
      startPos: Position(sx, sy),
      startDir: up,
      goal: Position(gx, gy),
      walls: walls,
      enemies: en,
    );
  }

  Enemy _duck(int x, int y, Direction d, List<CommandType> p) => Enemy(
    position: Position(x, y),
    direction: d,
    type: EnemyType.duck,
    emoji: "🦆",
    patrolRoute: p,
    sightRange: 3,
  );
  Enemy _croc(int x, int y, Direction d, List<CommandType> p) => Enemy(
    position: Position(x, y),
    direction: d,
    type: EnemyType.croc,
    emoji: "🐊",
    patrolRoute: p,
    sightRange: 2,
  );

  // MANUALLY CRAFTED 50 LEVELS ( Difficulty Curve)
  LevelConfig _getLevelData(int lvl) {
    switch (lvl) {
      // FASE 1: PENGENALAN (1-5)
      case 1:
        return _lvl(1, 5, 5, 4, 2, 4, 2, 1, [], []);
      case 2:
        return _lvl(2, 5, 5, 6, 1, 4, 3, 2, [2, 3, 2, 4], []);
      case 3:
        return _lvl(3, 6, 6, 12, 1, 5, 4, 1, [1, 2, 2, 2, 3, 2, 4, 2], []);
      case 4:
        return _lvl(
          4,
          6,
          6,
          7,
          2,
          5,
          2,
          0,
          [1, 2, 3, 2],
          [
            _duck(4, 2, lt, [w]),
          ],
        );
      case 5:
        return _lvl(
          5,
          6,
          6,
          13,
          1,
          5,
          5,
          1,
          [1, 3, 2, 3, 3, 3],
          [
            _duck(4, 3, rt, [w]),
          ],
        );

      // FASE 2: WAITING & PATROLS (6-15)
      case 6:
        return _lvl(6, 6, 6, 10, 2, 5, 2, 0, [], [
          _duck(0, 2, rt, [f, f, f, f, l, l, f, f, f, f, l, l]),
        ]);
      case 7:
        return _lvl(
          7,
          7,
          7,
          12,
          3,
          6,
          3,
          0,
          [4, 3],
          [
            _duck(1, 3, rt, [f, w, f, l, l, f, w, f, l, l]),
          ],
        );
      case 8:
        return _lvl(
          8,
          7,
          7,
          14,
          1,
          6,
          5,
          0,
          [0, 3, 1, 3, 5, 3, 4, 3, 5, 3, 6, 3],
          [
            _duck(2, 3, dn, [w, r, r, w, l, l]),
          ],
        );
      case 9:
        return _lvl(
          9,
          7,
          7,
          15,
          0,
          6,
          6,
          0,
          [3, 1, 3, 2, 3, 4, 3, 5],
          [
            _duck(1, 3, rt, [w, l, l, w, r, r]),
            _duck(5, 3, lt, [w, l, l, w, r, r]),
          ],
        );
      case 10:
        return _lvl(
          10,
          8,
          8,
          16,
          1,
          7,
          6,
          1,
          [1, 5, 2, 5, 3, 5, 5, 5, 6, 5, 3, 2, 3, 3],
          [
            _duck(4, 5, dn, [l, l]),
          ],
        );
      case 11:
        return _lvl(
          11,
          7,
          7,
          16,
          3,
          6,
          3,
          1,
          [2, 2, 4, 2],
          [
            _duck(3, 3, dn, [l, l, w, l, l, w]),
          ],
        );
      case 12:
        return _lvl(
          12,
          6,
          8,
          15,
          1,
          7,
          4,
          1,
          [2, 3, 2, 4, 3, 3, 3, 4],
          [
            _duck(0, 2, rt, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 13:
        return _lvl(
          13,
          7,
          7,
          14,
          0,
          6,
          6,
          0,
          [1, 1, 1, 2, 1, 3, 1, 4, 5, 1, 5, 2, 5, 3, 5, 4],
          [
            _duck(3, 0, dn, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
          ],
        );
      case 14:
        return _lvl(
          14,
          8,
          6,
          16,
          0,
          5,
          7,
          0,
          [2, 1, 2, 3, 5, 2, 5, 4],
          [
            _duck(3, 5, up, [f, f, f, l, l, f, f, f, l, l]),
            _duck(4, 0, dn, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 15:
        return _lvl(
          15,
          8,
          8,
          18,
          4,
          7,
          4,
          0,
          [2, 2, 2, 3, 5, 2, 5, 3, 2, 6, 5, 6],
          [
            _duck(1, 4, rt, [w, r, w, l]),
            _duck(6, 4, lt, [w, l, w, r]),
            _duck(4, 2, dn, [w]),
          ],
        );

      // FASE 3: CROCODILE JUMPER (16-25)
      case 16:
        return _lvl(16, 6, 7, 8, 3, 6, 3, 0, [], [
          _croc(3, 3, lt, [w]),
        ]);
      case 17:
        return _lvl(
          17,
          7,
          7,
          12,
          1,
          6,
          5,
          1,
          [2, 4, 4, 4],
          [
            _croc(1, 2, rt, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 18:
        return _lvl(
          18,
          8,
          7,
          14,
          7,
          6,
          0,
          0,
          [3, 1, 3, 2, 3, 4, 3, 5],
          [
            _croc(0, 3, rt, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 19:
        return _lvl(
          19,
          7,
          8,
          16,
          3,
          7,
          3,
          0,
          [2, 3, 4, 3, 2, 4, 4, 4],
          [
            _croc(0, 5, rt, [f, l, l, f, r, r]),
            _duck(6, 2, lt, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 20:
        return _lvl(
          20,
          8,
          8,
          18,
          1,
          7,
          6,
          0,
          [1, 3, 2, 3, 5, 3, 6, 3],
          [
            _croc(3, 7, up, [f, f, l, l, f, f, l, l]),
            _croc(4, 0, dn, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 21:
        return _lvl(
          21,
          7,
          7,
          14,
          0,
          6,
          6,
          6,
          [1, 5, 1, 4, 1, 3, 1, 2, 5, 5, 5, 4, 5, 3, 5, 2],
          [
            _duck(3, 6, up, [f, f, f, f, l, l, f, f, f, f, l, l]),
          ],
        );
      case 22:
        return _lvl(
          22,
          8,
          8,
          20,
          0,
          7,
          7,
          0,
          [3, 3, 3, 4, 4, 3, 4, 4],
          [
            _croc(1, 1, rt, [w]),
            _croc(6, 6, lt, [w]),
            _duck(0, 4, rt, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 23:
        return _lvl(
          23,
          7,
          8,
          18,
          3,
          7,
          3,
          0,
          [1, 2, 2, 2, 4, 2, 5, 2, 1, 5, 2, 5, 4, 5, 5, 5],
          [
            _croc(3, 3, dn, [w, w, l, l]),
            _croc(3, 4, up, [w, w, l, l]),
          ],
        );
      case 24:
        return _lvl(
          24,
          8,
          7,
          20,
          1,
          6,
          6,
          0,
          [2, 1, 2, 2, 2, 3, 2, 4, 5, 2, 5, 3, 5, 4, 5, 5],
          [
            _duck(3, 0, dn, [f, f, f, f, l, l, f, f, f, f, l, l]),
            _croc(7, 3, lt, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 25:
        return _lvl(
          25,
          8,
          9,
          22,
          4,
          8,
          4,
          0,
          [2, 2, 6, 2, 2, 6, 6, 6],
          [
            _croc(0, 4, rt, [f, f, f, l, l, f, f, f, l, l]),
            _croc(8, 4, lt, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );

      // FASE 4: MAZE & CROSSFIRE (26-40)
      case 26:
        return _lvl(
          26,
          7,
          7,
          18,
          0,
          6,
          6,
          0,
          [1, 1, 1, 3, 1, 5, 3, 1, 3, 3, 3, 5, 5, 1, 5, 3, 5, 5],
          [
            _duck(2, 6, up, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
          ],
        );
      case 27:
        return _lvl(
          27,
          8,
          8,
          20,
          1,
          7,
          6,
          1,
          [2, 2, 3, 2, 4, 2, 5, 2, 2, 5, 3, 5, 4, 5, 5, 5],
          [
            _croc(0, 3, rt, [f, f, w, l, l, f, f, w, l, l]),
            _croc(7, 4, lt, [f, f, w, l, l, f, f, w, l, l]),
          ],
        );
      case 28:
        return _lvl(
          28,
          7,
          9,
          22,
          3,
          8,
          3,
          0,
          [1, 4, 2, 4, 4, 4, 5, 4],
          [
            _duck(3, 2, dn, [f, f, l, l, f, f, l, l]),
            _duck(3, 6, up, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 29:
        return _lvl(
          29,
          8,
          7,
          24,
          0,
          3,
          7,
          3,
          [2, 0, 2, 1, 2, 5, 2, 6, 5, 0, 5, 1, 5, 5, 5, 6],
          [
            _croc(3, 1, dn, [f, f, l, l, f, f, l, l]),
            _croc(4, 5, up, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 30:
        return _lvl(
          30,
          8,
          9,
          25,
          4,
          8,
          4,
          0,
          [1, 2, 3, 2, 5, 2, 7, 2, 1, 6, 3, 6, 5, 6, 7, 6],
          [
            _duck(0, 4, rt, [f, f, f, f, f, f, l, l, f, f, f, f, f, f, l, l]),
          ],
        );
      case 31:
        return _lvl(
          31,
          7,
          7,
          20,
          3,
          6,
          3,
          0,
          [1, 1, 1, 5, 5, 1, 5, 5],
          [
            _croc(1, 3, rt, [f, f, l, l, f, f, l, l]),
            _duck(3, 3, up, [w, r, r, w, l, l]),
          ],
        );
      case 32:
        return _lvl(
          32,
          8,
          8,
          24,
          1,
          7,
          6,
          0,
          [2, 1, 2, 2, 2, 5, 2, 6, 5, 1, 5, 2, 5, 5, 5, 6],
          [
            _croc(3, 0, dn, [f, f, f, l, l, f, f, f, l, l]),
            _croc(4, 7, up, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 33:
        return _lvl(
          33,
          7,
          9,
          26,
          0,
          8,
          6,
          0,
          [1, 2, 2, 2, 4, 2, 5, 2, 1, 6, 2, 6, 4, 6, 5, 6],
          [
            _duck(3, 1, dn, [f, f, f, l, l, f, f, f, l, l]),
            _duck(3, 7, up, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 34:
        return _lvl(
          34,
          8,
          7,
          28,
          0,
          6,
          7,
          0,
          [2, 1, 3, 1, 4, 1, 5, 1, 2, 5, 3, 5, 4, 5, 5, 5],
          [
            _croc(0, 3, rt, [f, f, f, l, l, f, f, f, l, l]),
            _duck(7, 3, lt, [f, f, f, f, l, l, f, f, f, f, l, l]),
          ],
        );
      case 35:
        return _lvl(
          35,
          8,
          9,
          30,
          4,
          8,
          4,
          0,
          [2, 3, 3, 3, 4, 3, 5, 3, 2, 5, 3, 5, 4, 5, 5, 5],
          [
            _croc(1, 4, rt, [f, f, l, l, f, f, l, l]),
            _croc(6, 4, lt, [f, f, l, l, f, f, l, l]),
            _duck(4, 1, dn, [w, l, l, w, r, r]),
          ],
        );
      case 36:
        return _lvl(
          36,
          7,
          7,
          24,
          0,
          0,
          6,
          6,
          [1, 1, 1, 3, 1, 5, 3, 1, 3, 3, 3, 5],
          [
            _duck(2, 0, dn, [f, f, f, f, l, l, f, f, f, f, l, l]),
            _duck(4, 6, up, [f, f, f, f, l, l, f, f, f, f, l, l]),
          ],
        );
      case 37:
        return _lvl(
          37,
          8,
          8,
          28,
          0,
          7,
          7,
          0,
          [2, 0, 2, 1, 2, 2, 5, 5, 5, 6, 5, 7],
          [
            _croc(3, 4, rt, [f, l, l, f, r, r]),
            _croc(4, 3, lt, [f, l, l, f, r, r]),
          ],
        );
      case 38:
        return _lvl(
          38,
          7,
          9,
          30,
          3,
          8,
          3,
          0,
          [1, 2, 1, 3, 1, 5, 1, 6, 5, 2, 5, 3, 5, 5, 5, 6],
          [
            _duck(3, 4, rt, [w, r, r, w, l, l]),
            _duck(3, 5, lt, [w, r, r, w, l, l]),
          ],
        );
      case 39:
        return _lvl(
          39,
          8,
          7,
          32,
          1,
          6,
          6,
          1,
          [1, 2, 2, 2, 3, 2, 4, 4, 5, 4, 6, 4],
          [
            _croc(0, 5, rt, [f, f, f, l, l, f, f, f, l, l]),
            _croc(7, 1, lt, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 40:
        return _lvl(
          40,
          8,
          9,
          35,
          4,
          8,
          4,
          0,
          [2, 2, 5, 2, 2, 4, 5, 4, 2, 6, 5, 6],
          [
            _duck(1, 1, dn, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
            _duck(6, 7, up, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
          ],
        );

      // FASE 5: ELITE INFILTRATOR (41-50)
      case 41:
        return _lvl(
          41,
          7,
          7,
          30,
          3,
          6,
          3,
          0,
          [1, 1, 5, 1, 1, 5, 5, 5],
          [
            _croc(1, 3, rt, [f, f, l, l, f, f, l, l]),
            _croc(5, 3, lt, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 42:
        return _lvl(
          42,
          8,
          8,
          35,
          0,
          7,
          7,
          0,
          [2, 2, 2, 3, 3, 2, 4, 5, 5, 4, 5, 5],
          [
            _duck(0, 3, rt, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
            _croc(7, 4, lt, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      case 43:
        return _lvl(
          43,
          7,
          9,
          35,
          3,
          8,
          3,
          0,
          [2, 1, 4, 1, 2, 3, 4, 3, 2, 5, 4, 5, 2, 7, 4, 7],
          [
            _duck(0, 4, rt, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
          ],
        );
      case 44:
        return _lvl(
          44,
          8,
          7,
          38,
          1,
          6,
          6,
          0,
          [1, 2, 2, 2, 3, 2, 4, 4, 5, 4, 6, 4],
          [
            _croc(0, 1, rt, [f, f, f, l, l, f, f, f, l, l]),
            _croc(7, 5, lt, [f, f, f, l, l, f, f, f, l, l]),
            _duck(4, 2, dn, [w]),
          ],
        );
      case 45:
        return _lvl(
          45,
          8,
          9,
          40,
          4,
          8,
          4,
          0,
          [1, 4, 2, 4, 5, 4, 6, 4],
          [
            _croc(3, 1, dn, [f, f, f, l, l, f, f, f, l, l]),
            _croc(4, 7, up, [f, f, f, l, l, f, f, f, l, l]),
            _duck(0, 4, rt, [w]),
          ],
        );
      case 46:
        return _lvl(
          46,
          7,
          7,
          35,
          0,
          6,
          6,
          0,
          [2, 1, 2, 2, 2, 3, 4, 3, 4, 4, 4, 5],
          [
            _duck(1, 0, dn, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
            _duck(5, 6, up, [f, f, f, f, f, l, l, f, f, f, f, f, l, l]),
          ],
        );
      case 47:
        return _lvl(
          47,
          8,
          8,
          40,
          1,
          7,
          6,
          1,
          [2, 2, 5, 2, 2, 5, 5, 5],
          [
            _croc(0, 3, rt, [f, f, f, l, l, f, f, f, l, l]),
            _croc(7, 4, lt, [f, f, f, l, l, f, f, f, l, l]),
            _croc(3, 0, dn, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 48:
        return _lvl(
          48,
          7,
          9,
          45,
          3,
          8,
          3,
          0,
          [1, 2, 2, 2, 4, 2, 5, 2, 1, 6, 2, 6, 4, 6, 5, 6],
          [
            _duck(3, 4, up, [w, r, r, w, l, l]),
            _croc(0, 4, rt, [f, f, l, l, f, f, l, l]),
            _croc(6, 4, lt, [f, f, l, l, f, f, l, l]),
          ],
        );
      case 49:
        return _lvl(
          49,
          8,
          7,
          45,
          0,
          6,
          7,
          0,
          [3, 1, 3, 2, 3, 3, 4, 3, 4, 4, 4, 5],
          [
            _croc(1, 5, up, [f, f, l, l, f, f, l, l]),
            _croc(6, 1, dn, [f, f, l, l, f, f, l, l]),
            _duck(2, 0, dn, [f, f, f, l, l, f, f, f, l, l]),
          ],
        );
      // LEVEL 50: BOSS STAGE
      case 50:
        return _lvl(
          50,
          8,
          9,
          50,
          4,
          8,
          4,
          0,
          [2, 2, 3, 2, 4, 2, 5, 2, 2, 6, 3, 6, 4, 6, 5, 6, 2, 4, 5, 4],
          [
            _croc(0, 4, rt, [f, f, f, l, l, f, f, f, l, l]),
            _croc(7, 4, lt, [f, f, f, l, l, f, f, f, l, l]),
            _duck(3, 1, dn, [w, w, r, r, w, w, l, l]),
            _duck(4, 7, up, [w, w, r, r, w, w, l, l]),
          ],
        );

      default:
        return _getLevelData(1);
    }
  }

  void _loadLevel(int targetLevel) {
    setState(() {
      level = targetLevel;
      currentConfig = _getLevelData(level);

      isPlaying = false;
      isGameOver = false;
      isVictory = false;
      commandQueue.clear();
      activeCommandIndex = -1;

      player = Entity(
        position: Position(currentConfig.startPos.x, currentConfig.startPos.y),
        direction: currentConfig.startDir,
      );

      enemies = currentConfig.enemies.map((e) => e.clone()).toList();
      isLoading = false;
    });
  }

  Future<void> _executeSequence() async {
    if (commandQueue.isEmpty || isPlaying) return;

    setState(() {
      isPlaying = true;
      isGameOver = false;
    });

    for (int i = 0; i < commandQueue.length; i++) {
      if (isGameOver || isVictory) break;

      setState(() => activeCommandIndex = i);

      // SFX: Gerakan Player
      CommandType currentCmd = commandQueue[i];
      if (currentCmd == CommandType.forward) {
        _audio.playSFX('sfx_step.mp3', volume: 0.7);
      } else if (currentCmd == CommandType.turnLeft ||
          currentCmd == CommandType.turnRight) {
        _audio.playSFX('sfx_turn.mp3', volume: 0.5);
      }

      HapticFeedback.lightImpact();

      _processEntityCommand(player, currentCmd);

      // Gerakan Musuh
      for (var enemy in enemies) {
        CommandType enemyCmd = enemy.getNextCommand();
        // SFX Khusus Lompatan Buaya
        if (enemy.type == EnemyType.croc && enemyCmd == CommandType.forward) {
          _audio.playSFX('sfx_croc_jump.mp3', volume: 0.6);
        }
        _processEntityCommand(enemy, enemyCmd);
      }

      setState(() {});
      _checkGameState();

      // Delay visual animasi
      await Future.delayed(const Duration(milliseconds: 500));
    }

    // Cek jika antrean habis tapi belum menang/kalah
    setState(() {
      isPlaying = false;
      activeCommandIndex = -1;
      if (!isVictory && !isGameOver) {
        // SFX: Gagal (Kehabisan Langkah)
        _audio.playSFX('sfx_fail.mp3');
        _showDialog(
          "SYSTEM FAILURE",
          "Kehabisan memori tugas. Infiltrasi dihentikan.",
          Colors.orange,
        );
      }
    });
  }

  void _processEntityCommand(dynamic entity, CommandType cmd) {
    switch (cmd) {
      case CommandType.forward:
        // Logika Lompatan Buaya (2 kotak)
        int steps = (entity is Enemy && entity.type == EnemyType.croc) ? 2 : 1;
        Position nextPos = _getNextPositionInDirection(
          entity.position,
          entity.direction,
          steps,
        );

        if (_isPositionValid(nextPos)) {
          entity.position = nextPos;
        } else if (steps == 2) {
          // Jika lompat 2 mentok, coba gerak 1 kotak (fitur premium buaya)
          Position fallbackPos = _getNextPositionInDirection(
            entity.position,
            entity.direction,
            1,
          );
          if (_isPositionValid(fallbackPos)) entity.position = fallbackPos;
        }
        break;
      case CommandType.turnLeft:
        entity.direction = _rotateDirection(entity.direction, -1);
        break;
      case CommandType.turnRight:
        entity.direction = _rotateDirection(entity.direction, 1);
        break;
      case CommandType.wait:
        break;
    }
  }

  Direction _rotateDirection(Direction current, int shift) {
    int nextIndex = (current.index + shift) % 4;
    if (nextIndex < 0) nextIndex += 4;
    return Direction.values[nextIndex];
  }

  Position _getNextPositionInDirection(Position pos, Direction dir, int steps) {
    switch (dir) {
      case Direction.up:
        return Position(pos.x, pos.y - steps);
      case Direction.down:
        return Position(pos.x, pos.y + steps);
      case Direction.left:
        return Position(pos.x - steps, pos.y);
      case Direction.right:
        return Position(pos.x + steps, pos.y);
    }
  }

  bool _isPositionValid(Position pos) {
    if (pos.x < 0 ||
        pos.x >= currentConfig.cols ||
        pos.y < 0 ||
        pos.y >= currentConfig.rows)
      return false;
    for (var wall in currentConfig.walls) {
      if (wall == pos) return false;
    }
    return true;
  }

  void _checkGameState() {
    // 1. Cek Kemenangan
    if (player.position == currentConfig.goal) {
      isVictory = true;
      isGameOver = true;

      // SFX: Menang
      _audio.playSFX('sfx_victory.mp3');
      HapticFeedback.heavyImpact();

      // Save Progress (Unlocked & HighScore)
      if (level < maxLevel) {
        _saveProgress(level + 1);
        unlockedLevel = unlockedLevel < level + 1 ? level + 1 : unlockedLevel;
      } else {
        // Jika tamat level 50, hs tetap 50
        _saveProgress(50);
      }

      _showDialog(
        "MISSION CLEARED",
        "Titik panas berhasil diamankan. Melanjutkan infiltrasi...",
        cyanGlow,
        isWin: true,
      );
      return;
    }

    // 2. Cek Tabrakan Fisik
    for (var enemy in enemies) {
      if (enemy.position == player.position) {
        _triggerGameOver("Tertangkap! Terjadi kontak fisik dengan penjaga.");
        return;
      }
    }

    // 3. Cek Pandangan Musuh
    for (var enemy in enemies) {
      List<Position> los = _getLineOfSight(enemy);
      if (los.contains(player.position)) {
        _triggerGameOver("Terdeteksi! Anda masuk ke area pandang musuh.");
        return;
      }
    }
  }

  List<Position> _getLineOfSight(Enemy enemy) {
    List<Position> los = [];
    Position current = Position(enemy.position.x, enemy.position.y);
    for (int i = 0; i < enemy.sightRange; i++) {
      current = _getNextPositionInDirection(current, enemy.direction, 1);
      if (!_isPositionValid(current)) break; // Terhalang tembok/batas
      los.add(current);
    }
    return los;
  }

  void _triggerGameOver(String message) {
    isGameOver = true;

    // SFX: Kalah (Ketahuan)
    _audio.playSFX('sfx_detected.mp3');
    HapticFeedback.vibrate();

    _showDialog("MISSION FAILED", message, redGlow, isWin: false);
  }

  void _showDialog(
    String title,
    String content,
    Color color, {
    bool isWin = false,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: panelColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.withOpacity(0.5), width: 1.5),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        content: Text(content, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _loadLevel(isWin && level < maxLevel ? level + 1 : level);
            },
            child: Text(
              isWin
                  ? (level == maxLevel ? "TAMAT" : "LANJUT AREA KEDEPAN")
                  : "RESET POSISI",
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // PERFECT MATCH UI - SCI-FI / CYBERPUNK
  // ==========================================
  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        backgroundColor: bgDark,
        body: Center(child: CircularProgressIndicator(color: cyanGlow)),
      );
    }

    return Scaffold(
      backgroundColor: bgDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopHeader(),
            _buildStatusChips(),
            Expanded(child: _buildGameGrid()),
            _buildCommandPanel(),
            _buildControlPalette(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Tombol Audio (Premium Feature)
          GestureDetector(
            onTap: () async {
              await _audio.toggleMute(); // SINKRONISASI ASYNC SAAT DITEKAN
              setState(() {});
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: panelColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _audio.isMuted
                    ? Icons.volume_off_rounded
                    : Icons.volume_up_rounded,
                color: _audio.isMuted ? textMuted : cyanGlow,
                size: 24,
              ),
            ),
          ),
          Column(
            children: [
              Text(
                "INFILTRATION",
                style: TextStyle(
                  color: cyanGlow,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                "Area $level",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          GestureDetector(
            onTap: isPlaying
                ? null
                : () {
                    _audio.playSFX('sfx_ui_click.mp3', volume: 0.5);
                    _loadLevel(level);
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: panelColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(Icons.refresh_rounded, color: textMuted, size: 20),
                  const SizedBox(height: 2),
                  Text(
                    "RESET",
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusChips() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _buildChip(
            icon: Icons.memory,
            iconColor: cyanGlow,
            title: "KAPASITAS MEMORI",
            value: "${commandQueue.length} / ${currentConfig.maxCommands}",
            valColor: cyanGlow,
            flex: 3,
          ),
          const SizedBox(width: 8),
          // MENAMPILKAN HIGHSCORE DI UI
          _buildChip(
            icon: Icons.emoji_events_rounded,
            iconColor: Colors.amber,
            title: "TERTINGGI",
            value: "Area $highScoreLevel",
            valColor: Colors.amber,
            flex: 2,
          ),
          const SizedBox(width: 8),
          _buildChip(
            icon: Icons.star_border_rounded,
            iconColor: cyanGlow,
            title: "TUJUAN",
            value: "Capai Titik Panas",
            valColor: Colors.white,
            flex: 4,
          ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required Color valColor,
    required int flex,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 7,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      color: valColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGameGrid() {
    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double tileSize = min(
            (constraints.maxWidth - 32) / currentConfig.cols,
            (constraints.maxHeight - 32) / currentConfig.rows,
          ).floorToDouble();
          final double boardWidth = tileSize * currentConfig.cols;
          final double boardHeight = tileSize * currentConfig.rows;

          return Container(
            width: boardWidth + 4,
            height: boardHeight + 4,
            decoration: BoxDecoration(
              color: const Color(0xFF0D121B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cyanGlow.withOpacity(0.5), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: cyanGlow.withOpacity(0.15),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Floor Grid Lines
                for (int x = 0; x < currentConfig.cols; x++)
                  for (int y = 0; y < currentConfig.rows; y++)
                    Positioned(
                      left: x * tileSize,
                      top: y * tileSize,
                      width: tileSize,
                      height: tileSize,
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.white.withOpacity(0.04),
                            width: 1,
                          ),
                        ),
                      ),
                    ),

                // Danger Zones (Line of Sight)
                for (var enemy in enemies)
                  for (var losPos in _getLineOfSight(enemy))
                    Positioned(
                      left: losPos.x * tileSize,
                      top: losPos.y * tileSize,
                      width: tileSize,
                      height: tileSize,
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: enemy.type == EnemyType.croc
                              ? crocColor.withOpacity(0.1)
                              : redGlow.withOpacity(0.1),
                          border: Border.all(
                            color: enemy.type == EnemyType.croc
                                ? crocColor.withOpacity(0.6)
                                : redGlow.withOpacity(0.6),
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),

                // Obstacles / Rocks
                for (var wall in currentConfig.walls)
                  Positioned(
                    left: wall.x * tileSize,
                    top: wall.y * tileSize,
                    width: tileSize,
                    height: tileSize,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E2838),
                        borderRadius: BorderRadius.circular(8),
                        border: Border(
                          top: BorderSide(
                            color: Colors.white.withOpacity(0.15),
                            width: 2,
                          ),
                          left: BorderSide(
                            color: Colors.white.withOpacity(0.1),
                            width: 1,
                          ),
                          bottom: const BorderSide(
                            color: Colors.black54,
                            width: 3,
                          ),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black87,
                            blurRadius: 4,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          "🪨",
                          style: TextStyle(fontSize: tileSize * 0.5),
                        ),
                      ),
                    ),
                  ),

                // Goal (Hot Spring)
                Positioned(
                  left: currentConfig.goal.x * tileSize,
                  top: currentConfig.goal.y * tileSize,
                  width: tileSize,
                  height: tileSize,
                  child: Container(
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: redGlow.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: redGlow, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: redGlow.withOpacity(0.3),
                          blurRadius: 12,
                          spreadRadius: 2,
                        ),
                        BoxShadow(color: redGlow, blurRadius: 4),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        "♨️",
                        style: TextStyle(fontSize: tileSize * 0.6),
                      ),
                    ),
                  ),
                ),

                // Enemies
                for (var enemy in enemies)
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    left: enemy.position.x * tileSize,
                    top: enemy.position.y * tileSize,
                    width: tileSize,
                    height: tileSize,
                    child: Center(
                      child: AnimatedRotation(
                        turns: _getRotationTurns(enemy.direction),
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          enemy.emoji,
                          style: TextStyle(
                            fontSize: tileSize * 0.65,
                            shadows: const [
                              Shadow(
                                color: Colors.black,
                                blurRadius: 6,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // Player (Capybara using the provided Image Asset)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  left: player.position.x * tileSize,
                  top: player.position.y * tileSize,
                  width: tileSize,
                  height: tileSize,
                  child: Container(
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      border: Border.all(color: cyanGlow, width: 1.5),
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [
                        BoxShadow(
                          color: cyanGlow.withOpacity(0.3),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Center(
                      child: AnimatedRotation(
                        turns: _getRotationTurns(player.direction),
                        duration: const Duration(milliseconds: 300),
                        child: Image.asset(
                          'assets/images/stealth/capy.png',
                          width: tileSize * 0.7,
                          height: tileSize * 0.7,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Text(
                              "🦫",
                              style: TextStyle(fontSize: tileSize * 0.65),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCommandPanel() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.psychology, color: cyanGlow, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "PROGRAM PERGERAKAN",
                      style: TextStyle(
                        color: cyanGlow,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Susun perintah untuk mencapai titik panas",
                      style: TextStyle(color: textMuted, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: currentConfig.maxCommands,
                    itemBuilder: (context, index) {
                      bool isFilled = index < commandQueue.length;
                      bool isActive = index == activeCommandIndex;

                      return Container(
                        width: 38,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: isFilled
                              ? (isActive ? cyanGlow.withOpacity(0.2) : bgDark)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isFilled
                                ? (isActive ? cyanGlow : Colors.white24)
                                : textMuted.withOpacity(0.3),
                            width: isActive ? 2 : 1,
                          ),
                        ),
                        child: isFilled
                            ? Stack(
                                children: [
                                  Center(
                                    child: Icon(
                                      _getCommandIcon(commandQueue[index]),
                                      color: isActive ? cyanGlow : Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  // Tombol hapus command
                                  if (!isPlaying)
                                    Positioned(
                                      top: 0,
                                      right: 0,
                                      child: GestureDetector(
                                        onTap: () {
                                          _audio.playSFX(
                                            'sfx_ui_click.mp3',
                                            volume: 0.3,
                                          ); // SFX hapus
                                          setState(() {
                                            commandQueue.removeAt(index);
                                          });
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(1),
                                          decoration: const BoxDecoration(
                                            color: Colors.black54,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.close,
                                            color: redGlow,
                                            size: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            : Container(),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Tombol RUN
              GestureDetector(
                onTap: isPlaying || commandQueue.isEmpty
                    ? null
                    : _executeSequence,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 45,
                  width: 45,
                  decoration: BoxDecoration(
                    color: isPlaying || commandQueue.isEmpty
                        ? panelColor
                        : cyanGlow,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isPlaying || commandQueue.isEmpty
                          ? textMuted.withOpacity(0.5)
                          : Colors.white,
                      width: 2,
                    ),
                    boxShadow: isPlaying || commandQueue.isEmpty
                        ? []
                        : [
                            BoxShadow(
                              color: cyanGlow.withOpacity(0.5),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ],
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: isPlaying || commandQueue.isEmpty
                        ? textMuted
                        : bgDark,
                    size: 30,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildControlPalette() {
    bool isFull = commandQueue.length >= currentConfig.maxCommands;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildCmdBtn(
            CommandType.turnLeft,
            Icons.undo_rounded,
            "KIRI",
            isFull,
          ),
          _buildCmdBtn(
            CommandType.forward,
            Icons.arrow_upward_rounded,
            "MAJU",
            isFull,
          ),
          _buildCmdBtn(
            CommandType.turnRight,
            Icons.redo_rounded,
            "KANAN",
            isFull,
          ),
          _buildCmdBtn(
            CommandType.wait,
            Icons.hourglass_empty_rounded,
            "DIAM",
            isFull,
          ),
        ],
      ),
    );
  }

  Widget _buildCmdBtn(
    CommandType type,
    IconData icon,
    String label,
    bool isFull,
  ) {
    bool disabled = isPlaying || isFull;

    return GestureDetector(
      onTap: disabled
          ? null
          : () {
              // SFX: Klik UI
              _audio.playSFX('sfx_ui_click.mp3', volume: 0.6);
              HapticFeedback.lightImpact();
              setState(() {
                commandQueue.add(type);
              });
            },
      child: Opacity(
        opacity: disabled ? 0.4 : 1.0,
        child: Container(
          width: 80,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: panelColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.05)),
          ),
          child: Column(
            children: [
              Icon(icon, color: cyanGlow, size: 28),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _getRotationTurns(Direction dir) {
    switch (dir) {
      case Direction.up:
        return 0.0;
      case Direction.right:
        return 0.25;
      case Direction.down:
        return 0.5;
      case Direction.left:
        return 0.75;
    }
  }

  IconData _getCommandIcon(CommandType cmd) {
    switch (cmd) {
      case CommandType.forward:
        return Icons.arrow_upward_rounded;
      case CommandType.turnLeft:
        return Icons.undo_rounded;
      case CommandType.turnRight:
        return Icons.redo_rounded;
      case CommandType.wait:
        return Icons.hourglass_empty_rounded;
    }
  }
}
