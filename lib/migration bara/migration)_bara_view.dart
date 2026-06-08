import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:math';
import 'dart:ui';

// ==========================================
// MODEL DATA MIGRASI ASSET
// ==========================================
enum AnimalType { empty, capybara, duck, monkey, turtle, frog, stone }

class MigrationTile {
  final AnimalType type;
  bool isMatched;
  bool isLocked; // Rintangan: Batu tidak bisa digeser

  MigrationTile({required this.type, this.isMatched = false, this.isLocked = false});

  String get imagePath {
    switch (type) {
      case AnimalType.capybara: return 'assets/images/migration/capybara.png';
      case AnimalType.duck:     return 'assets/images/migration/duck.png';
      case AnimalType.monkey:   return 'assets/images/migration/monkey.png';
      case AnimalType.turtle:   return 'assets/images/migration/turtle.png';
      case AnimalType.frog:     return 'assets/images/migration/frog.png';
      case AnimalType.stone:    return 'assets/images/migration/stone.png';
      default: return '';
    }
  }
}

// ==========================================
// MAIN GAME STATE
// ==========================================
class CapyMigrationScreen extends StatefulWidget {
  const CapyMigrationScreen({super.key});

  @override
  State<CapyMigrationScreen> createState() => _CapyMigrationScreenState();
}

class _CapyMigrationScreenState extends State<CapyMigrationScreen> {
  final int gridSize = 6; // Grid Premium 6x6
  late List<List<MigrationTile>> board;

  int level = 1;
  final int maxLevel = 50;
  int maxClearedLevel = 1;

  int movesLeft = 30;
  bool isAnimating = false;

  // Target Migrasi per Level
  Map<AnimalType, int> targets = {};
  Map<AnimalType, int> currentCleared = {};

  // Deteksi Swipe Jari Player
  int? activeRow;
  int? activeCol;
  Offset? _startPanOffset;

  final Random rng = Random();

  @override
  void initState() {
    super.initState();
    _loadGameProgress();
    _initLevelProgress(level);
  }

  // ==========================================
  // LOGIC: LOCAL STORAGE进度
  // ==========================================
  Future<void> _loadGameProgress() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      maxClearedLevel = prefs.getInt('capy_migration_level') ?? 1;
      level = maxClearedLevel;
    });
    _initLevelProgress(level);
  }

  Future<void> _saveGameProgress(int targetLevel) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('capy_migration_level', targetLevel);
  }

  // ==========================================
  // LOGIC: PROCEDURAL LEVEL SETUP
  // ==========================================
  void _initLevelProgress(int targetLevel) {
    setState(() {
      level = targetLevel;
      isAnimating = false;

      // Scaling kesulitan moves
      movesLeft = max(15, 35 - (level ~/ 2));

      // Reset Target
      targets = {
        AnimalType.capybara: 10 + (level * 2),
        AnimalType.duck: 8 + (level * 2),
      };
      currentCleared = {
        AnimalType.capybara: 0,
        AnimalType.duck: 0,
        AnimalType.monkey: 0,
        AnimalType.turtle: 0,
        AnimalType.frog: 0,
      };

      // Tambah variasi jenis hewan seiring naiknya level
      if (level >= 5) targets[AnimalType.monkey] = 10 + level;
      if (level >= 12) targets[AnimalType.turtle] = 8 + level;
      if (level >= 25) targets[AnimalType.frog] = 5 + level;

      _generateValidBoard();
    });
  }

  void _generateValidBoard() {
    board = List.generate(gridSize, (_) => List.generate(gridSize, (_) => MigrationTile(type: AnimalType.empty)));
    
    // Isi board secara acak, pastikan tidak ada match instan di awal game
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        board[r][c] = MigrationTile(type: _getRandomAnimalForLevel());
      }
    }

    // Suntikkan rintangan batu gembok (Locked) di level 8 ke atas
    if (level >= 8) {
      int stoneCount = min(4, level ~/ 7);
      for (int i = 0; i < stoneCount; i++) {
        int r = rng.nextInt(gridSize);
        int c = rng.nextInt(gridSize);
        board[r][c] = MigrationTile(type: AnimalType.stone, isLocked: true);
      }
    }

    // Bersihkan match liar bawaan lahir di awal generator
    _checkAndClearMatches(isInitialCheck: true);
  }

  AnimalType _getRandomAnimalForLevel() {
    List<AnimalType> available = [AnimalType.capybara, AnimalType.duck];
    if (level >= 5) available.add(AnimalType.monkey);
    if (level >= 12) available.add(AnimalType.turtle);
    if (level >= 25) available.add(AnimalType.frog);
    return available[rng.nextInt(available.length)];
  }

  // ==========================================
  // LOGIC: RUBIK'S 2D ARRAY MANIPULATION (SLIDER)
  // ==========================================
  void _slideRow(int rowIdx, bool toRight) {
    // Validasi gembok batu rintangan
    for (var tile in board[rowIdx]) {
      if (tile.isLocked) {
        HapticFeedback.vibrate();
        return;
      }
    }

    setState(() {
      isAnimating = true;
      movesLeft--;
      List<MigrationTile> row = board[rowIdx];
      if (toRight) {
        MigrationTile last = row.removeLast();
        row.insert(0, last);
      } else {
        MigrationTile first = row.removeAt(0);
        row.add(first);
      }
    });

    HapticFeedback.mediumImpact();
    _processGameTurn();
  }

  void _slideColumn(int colIdx, bool toDown) {
    // Validasi gembok batu rintangan
    for (int r = 0; r < gridSize; r++) {
      if (board[r][colIdx].isLocked) {
        HapticFeedback.vibrate();
        return;
      }
    }

    setState(() {
      isAnimating = true;
      movesLeft--;
      List<MigrationTile> column = List.generate(gridSize, (r) => board[r][colIdx]);
      
      if (toDown) {
        MigrationTile last = column.removeLast();
        column.insert(0, last);
      } else {
        MigrationTile first = column.removeAt(0);
        column.add(first);
      }

      for (int r = 0; r < gridSize; r++) {
        board[r][colIdx] = column[r];
      }
    });

    HapticFeedback.mediumImpact();
    _processGameTurn();
  }

  // ==========================================
  // LOGIC: RECURSIVE CASCADE MATCH ENGINE
  // ==========================================
  void _processGameTurn() async {
    bool hasMatches = await _checkAndClearMatches();
    
    // Rekursif Loop: Jika ada kombo berantai akibat jatuhnya hewan, hancurkan terus!
    while (hasMatches) {
      await Future.delayed(const Duration(milliseconds: 350));
      _cascadeGravity();
      await Future.delayed(const Duration(milliseconds: 250));
      hasMatches = await _checkAndClearMatches();
    }

    setState(() {
      isAnimating = false;
    });

    _checkGameStatus();
  }

  Future<bool> _checkAndClearMatches({bool isInitialCheck = false}) async {
    bool foundMatch = false;
    List<List<bool>> matchGrid = List.generate(gridSize, (_) => List.filled(gridSize, false));

    // 1. Cek Horisontal (Match 3 atau lebih)
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize - 2; c++) {
        AnimalType t = board[r][c].type;
        if (t != AnimalType.empty && t != AnimalType.stone &&
            board[r][c + 1].type == t && board[r][c + 2].type == t) {
          matchGrid[r][c] = true;
          matchGrid[r][c + 1] = true;
          matchGrid[r][c + 2] = true;
          foundMatch = true;
        }
      }
    }

    // 2. Cek Vertikal (Match 3 atau lebih)
    for (int c = 0; c < gridSize; c++) {
      for (int r = 0; r < gridSize - 2; r++) {
        AnimalType t = board[r][c].type;
        if (t != AnimalType.empty && t != AnimalType.stone &&
            board[r + 1][c].type == t && board[r + 2][c].type == t) {
          matchGrid[r][c] = true;
          matchGrid[r + 1][c] = true;
          matchGrid[r + 2][c] = true;
          foundMatch = true;
        }
      }
    }

    if (foundMatch) {
      if (!isInitialCheck) HapticFeedback.heavyImpact();

      setState(() {
        for (int r = 0; r < gridSize; r++) {
          for (int c = 0; c < gridSize; c++) {
            if (matchGrid[r][c]) {
              AnimalType type = board[r][c].type;
              // Tambahkan skor ke tracker progress jika sesuai target
              if (currentCleared.containsKey(type)) {
                currentCleared[type] = currentCleared[type]! + 1;
              }
              // Set Kotak Jadi Kosong (Migrasi Sukses)
              board[r][c] = MigrationTile(type: AnimalType.empty);
            }
          }
        }
      });
    }

    return foundMatch;
  }

  // LOGIKA GRAVITASI CASCADE (Item atas jatuh ngisi bawah yang kosong)
  void _cascadeGravity() {
    setState(() {
      for (int c = 0; c < gridSize; c++) {
        // Tarik item ke bawah jika ada ruang kosong (empty)
        for (int r = gridSize - 1; r >= 0; r--) {
          if (board[r][c].type == AnimalType.empty) {
            for (int k = r - 1; k >= 0; k--) {
              if (board[k][c].type != AnimalType.empty && !board[k][c].isLocked) {
                board[r][c] = board[k][c];
                board[k][c] = MigrationTile(type: AnimalType.empty);
                break;
              }
            }
          }
        }
        // Isi baris paling atas yang bolong dengan hewan baru secara prosedural
        for (int r = 0; r < gridSize; r++) {
          if (board[r][c].type == AnimalType.empty) {
            board[r][c] = MigrationTile(type: _getRandomAnimalForLevel());
          }
        }
      }
    });
  }

  // ==========================================
  // JUDGEMENT: MENANG / KALAH RULE
  // ==========================================
  void _checkGameStatus() {
    // Cek apakah seluruh target migrasi terpenuhi
    bool allTargetsMet = true;
    targets.forEach((key, value) {
      if (currentCleared[key]! < value) allTargetsMet = false;
    });

    if (allTargetsMet) {
      _triggerWin();
    } else if (movesLeft <= 0) {
      _triggerGameOver();
    }
  }

  void _triggerWin() {
    int nextLvl = level + 1;
    if (nextLvl > maxClearedLevel) {
      maxClearedLevel = nextLvl;
      _saveGameProgress(maxClearedLevel);
    }

    _showResultDialog(
      title: "Migrasi Sukses! 🌲",
      content: "Kawanan hewan berhasil bermigrasi dengan selamat ke tempat istirahat Zen Capybara!",
      isWin: true,
      btnText: "Maju ke Level $nextLvl",
      onPressed: () {
        Navigator.pop(context);
        _initLevelProgress(nextLvl);
      },
    );
  }

  void _triggerGameOver() {
    _showResultDialog(
      title: "Kawanan Tersesat! 🏜️",
      content: "Kamu kehabisan Langkah (Moves). Rombongan hewan terjebak di jalur gembok!",
      isWin: false,
      btnText: "Coba Lagi",
      onPressed: () {
        Navigator.pop(context);
        _initLevelProgress(level);
      },
    );
  }

  void _showResultDialog({required String title, required String content, required bool isWin, required String btnText, required VoidCallback onPressed}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2E3440),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: isWin ? Colors.greenAccent : Colors.redAccent, width: 2)),
        title: Text(title, style: TextStyle(color: isWin ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 24)),
        content: Text(content, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.4)),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isWin ? Colors.green.shade700 : Colors.red.shade700,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: onPressed,
            child: Text(btnText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          )
        ],
      ),
    );
  }

  // ==========================================
  // SWIPE DETECTOR INTERACTION HANDLING
  // ==========================================
  void _onPanStart(DragStartDetails details) {
    _startPanOffset = details.localPosition;
  }

  void _onPanUpdate(DragUpdateDetails details, double totalGridSize) {
    if (_startPanOffset == null || isAnimating) return;

    Offset currentOffset = details.localPosition;
    double diffX = currentOffset.dx - _startPanOffset!.dx;
    double diffY = currentOffset.dy - _startPanOffset!.dy;

    // Threshold pergeseran jari minimal 35 pixel untuk mendeteksi trigger rotasi
    if (diffX.abs() > 35 || diffY.abs() > 35) {
      double tileWidth = totalGridSize / gridSize;
      
      // Hitung koordinat baris & kolom tempat jari pertama kali nempel
      int targetC = (_startPanOffset!.dx / tileWidth).clamp(0, gridSize - 1).toInt();
      int targetR = (_startPanOffset!.dy / tileWidth).clamp(0, gridSize - 1).toInt();

      _startPanOffset = null; // Lock gesture agar tidak trigger berkali-kali

      if (diffX.abs() > diffY.abs()) {
        // Gerakan Horizontal -> Menggeser Baris
        _slideRow(targetR, diffX > 0);
      } else {
        // Gerakan Vertikal -> Menggeser Kolom
        _slideColumn(targetC, diffY > 0);
      }
    }
  }

  // ==========================================
  // RENDER INTERFACE UI PREMIUM
  // ==========================================
  @override
  Widget build(BuildContext context) {
    double screenWidth = MediaQuery.of(context).size.width;
    double boardSize = screenWidth - 32; // Fit presisi margin layar kiri kanan

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A3A2B), Color(0xFF141F16)], // Vibe hutan bambu gelap premium
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // PREMIUM GLASSMORPHIC HUD TOP BAR
              _buildPremiumDashboard(),

              // TARGET TRACKER HUB
              _buildTargetTrackerHub(),

              const Spacer(),

              // CORE 2D RUBIK MATCH GRID BOARD
              Center(
                child: Container(
                  width: boardSize,
                  height: boardSize,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withOpacity(0.08), width: 1.5),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 20, offset: Offset(0, 10))],
                  ),
                  child: GestureDetector(
                    onPanStart: _onPanStart,
                    onPanUpdate: (details) => _onPanUpdate(details, boardSize - 20),
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridSize,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                      ),
                      itemCount: gridSize * gridSize,
                      itemBuilder: (context, index) {
                        int r = index ~/ gridSize;
                        int c = index % gridSize;
                        MigrationTile tile = board[r][c];

                        return _buildTileWidget(tile);
                      },
                    ),
                  ),
                ),
              ),

              const Spacer(),

              // INSTRUCTION FOOTER BANNER
              _buildFooterBanner(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPremiumDashboard() {
    return Container(
      margin: const EdgeInsets.all(16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("MIGRATION AREA", style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 2)),
                    const SizedBox(height: 4),
                    Text("Stage $level", style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      const Text("MOVES", style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
                      Text("$movesLeft", style: TextStyle(color: movesLeft <= 5 ? Colors.redAccent : Colors.amberAccent, fontSize: 22, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text("BEST STAGE", style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const SizedBox(height: 4),
                    Text("$maxClearedLevel", style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                  ],
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTargetTrackerHub() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: targets.keys.map((type) {
          int needed = targets[type]!;
          int current = currentCleared[type] ?? 0;
          bool isDone = current >= needed;

          // Mapping gambar mini icon untuk Tracker Target HUD
          String miniImg = '';
          if (type == AnimalType.capybara) miniImg = 'assets/images/migration/capybara.png';
          if (type == AnimalType.duck)     miniImg = 'assets/images/migration/duck.png';
          if (type == AnimalType.monkey)   miniImg = 'assets/images/migration/monkey.png';
          if (type == AnimalType.turtle)   miniImg = 'assets/images/migration/turtle.png';
          if (type == AnimalType.frog)     miniImg = 'assets/images/migration/frog.png';

          return AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDone ? Colors.green.withOpacity(0.2) : Colors.black26,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isDone ? Colors.greenAccent.withOpacity(0.5) : Colors.white10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(miniImg, width: 22, height: 22, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.pets, size: 16, color: Colors.amber)),
                const SizedBox(width: 6),
                Text(
                  "$current / $needed",
                  style: TextStyle(color: isDone ? Colors.greenAccent : Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                if (isDone) const Padding(padding: EdgeInsetsGeometry.only(left: 4), child: Icon(Icons.check_circle, color: Colors.greenAccent, size: 14)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTileWidget(MigrationTile tile) {
    if (tile.type == AnimalType.empty) return const SizedBox.shrink();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: tile.isLocked ? Colors.red.withOpacity(0.08) : Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: tile.isLocked ? Colors.redAccent.withOpacity(0.3) : Colors.white.withOpacity(0.05),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.all(4),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Gambar Utama Karakter Hewan Bermigrasi
          Image.asset(
            tile.imagePath,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              // Fallback aman berbentuk teks inisial seandainya file belum ke-load
              String fallbackText = "🐹";
              if (tile.type == AnimalType.duck) fallbackText = "🦆";
              if (tile.type == AnimalType.monkey) fallbackText = "🐒";
              if (tile.type == AnimalType.stone) fallbackText = "🪨";
              return Center(child: Text(fallbackText, style: const TextStyle(fontSize: 24)));
            },
          ),
          
          // Lapisan Gembok jika Tile bertipe Batu Rintangan (Locked Blocker)
          if (tile.isLocked)
            Container(
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(10)),
              child: const Center(child: Icon(Icons.lock, color: Colors.redAccent, size: 18)),
            ),
        ],
      ),
    );
  }

  Widget _buildFooterBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 24, left: 24, right: 24),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: const Text(
        "💡 CARA MAIN: Geser satu BARIS penuh atau KOLOM penuh seperti Rubik 2D untuk menjajajarkan 3 hewan sejenis!",
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4, letterSpacing: 0.3),
      ),
    );
  }
}