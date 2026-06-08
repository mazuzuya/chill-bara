import 'dart:async';
import 'package:flutter/material.dart';
// ==========================================
// ✅ 1. ADD IMPORT
// ==========================================
import 'package:shared_preferences/shared_preferences.dart';

class OnsenItem {
  final int id;
  final String type;
  final List<List<int>> shape; 
  final String emoji;
  final Color color;

  OnsenItem({
    required this.id,
    required this.type,
    required this.shape,
    required this.emoji,
    required this.color,
  });
}

class PlacedItem {
  final OnsenItem item;
  final int row;
  final int col;
  PlacedItem(this.item, this.row, this.col);
}

class LevelData {
  final int levelNumber;
  final int timeLimit;
  final int gridSize; 
  final Map<String, int> targetCounts;

  LevelData(this.levelNumber, this.timeLimit, this.gridSize, this.targetCounts);
}

class CapyOnsenScreen extends StatefulWidget {
  const CapyOnsenScreen({super.key});

  @override
  State<CapyOnsenScreen> createState() => _CapyOnsenScreenState();
}

class _CapyOnsenScreenState extends State<CapyOnsenScreen> {
  late List<List<int>> grid;
  List<PlacedItem> placedItems = [];

  // Variabel untuk Shadow/Hover Logic
  OnsenItem? hoveringItem;
  int hoverR = -1;
  int hoverC = -1;
  bool isHoverValid = false;

  // Leveling dengan Puzzle Packing Murni (Harus muat 100%)
  int currentLevelIndex = 0;
  final List<LevelData> levels = [
    // L1: 3x3 (9 Blok). Monyet(5) + Bebek(4) = 9
    LevelData(1, 25, 3, {'U-Monkey': 1, 'T-Duck': 1}),
    // L2: 4x4 (16 Blok). L-Capy(4)x2 + Capy-V(2)x2 + Capy-H(2)x2 = 16
    LevelData(2, 40, 4, {'L-Capy': 2, 'Capy-V': 2, 'Capy-H': 2}),
    // L3: 4x4 (16 Blok). Kombinasi campuran
    LevelData(3, 45, 4, {'U-Monkey': 1, 'T-Duck': 1, 'Capy-V': 1, 'Capy-H': 1, 'Yuzu': 3}),
    // L4: 5x5 (25 Blok).
    LevelData(4, 60, 5, {'U-Monkey': 1, 'T-Duck': 1, 'Capy-H': 5, 'L-Capy': 1, 'Capy-V': 1}),
    // L5 (Boss): 6x6 (36 Blok). 4 Set Monyet & Bebek = 36 Blok persis!
    LevelData(5, 75, 6, {'U-Monkey': 4, 'T-Duck': 4}), 
  ];

  // ==========================================
  // ✅ 2. HIGHSCORE VARIABLES & LOADING STATE
  // ==========================================
  bool isLoading = true; // Mencegah LateInitializationError sebelum data sinkron
  int savedHighScoreLevel = 1;

  Timer? _timer;
  int timeLeft = 0;
  bool isPlaying = false;

  // Inventori presisi dengan Rotasi tetap (Puzzle statis) (TETAP SAMA)
  final List<OnsenItem> inventory = [
    OnsenItem(id: 1, type: "Yuzu", emoji: "🍊", color: Colors.orange.shade300, shape: [[1]]),
    OnsenItem(id: 2, type: "Capy-H", emoji: "🐹", color: Colors.brown.shade300, shape: [[1, 1]]),
    OnsenItem(id: 3, type: "Capy-V", emoji: "🐹", color: Colors.brown.shade400, shape: [[1],[1]]),
    OnsenItem(id: 4, type: "L-Capy", emoji: "🐹", color: Colors.brown.shade500, shape: [[1, 0],[1, 0],[1, 1]]),
    OnsenItem(id: 5, type: "T-Duck", emoji: "🦆", color: Colors.yellow.shade400, shape: [[1, 1, 1],[0, 1, 0]]),
    OnsenItem(id: 6, type: "U-Monkey", emoji: "🐒", color: Colors.red.shade300, shape: [[1, 0, 1],[1, 1, 1]]),
  ];

  @override
  void initState() {
    super.initState();
    // ==========================================
    // ✅ 3. INITIALIZE LOADING PROGRESS
    // ==========================================
    _loadUnlockedLevel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ==========================================
  // ✅ 4. FUNGSI MUAT DATA AWAL (LOAD unlocked level)
  // ==========================================
  Future<void> _loadUnlockedLevel() async {
    final prefs = await SharedPreferences.getInstance();
    // Ambil level yang sudah terbuka, default 1 jika belum ada
    final unlockedLevel = prefs.getInt('level_pipeline_onsen') ?? 1;
    
    debugPrint("MEMUAT PROGRESS AWAL ONSEN: Level $unlockedLevel terbuka");

    setState(() {
      // Petakan nomor level ke Index List (Lvl 1 -> Index 0, Lvl 2 -> Index 1)
      currentLevelIndex = unlockedLevel - 1;
      
      // Pengaman: Jangan sampai index diluar batas list
      if (currentLevelIndex >= levels.length) {
        currentLevelIndex = levels.length - 1;
      }
      if (currentLevelIndex < 0) currentLevelIndex = 0;
      
      // Selesai memuat asinkron, UI siap dibangun, start level.
      isLoading = false; 
    });
    
    // Mulai level sekarang setelah data sinkron
    _startLevel(); 
  }

  // ==========================================
  // ✅ 5. FUNGSI SIMPAN HIGHSCORE (IMPROVED: HANYA SIMPAN JIKA LEBIH TINGGI)
  // ==========================================
  Future<void> _saveHighScore(int levelUnlocked) async {
    final prefs = await SharedPreferences.getInstance();
    
    // Ambil level yang sudah tersimpan fisik saat ini (Highscore terdaftar)
    final currentlySavedHigh = prefs.getInt('level_pipeline_onsen') ?? 1;

    // Logika Highscore: HANYA simpan jika level yang baru terbuka LEBIH BESAR
    if (levelUnlocked > currentlySavedHigh) {
      await prefs.setInt('level_pipeline_onsen', levelUnlocked);
      debugPrint("HIGHSCORE TERSIMPAN: Level $levelUnlocked terbuka permanen");
    } else {
      debugPrint("Progress tidak disimpan permanen. Lvl Tersimpan: $currentlySavedHigh, Lvl Mencapai: $levelUnlocked");
    }
  }

  void _startLevel() {
    // Pengaman jika isLoading masih true
    if (isLoading) return; 

    _timer?.cancel();
    int currentGridSize = levels[currentLevelIndex].gridSize;
    
    setState(() {
      grid = List.generate(currentGridSize, (_) => List.filled(currentGridSize, 0));
      placedItems.clear();
      timeLeft = levels[currentLevelIndex].timeLimit;
      isPlaying = true;
      hoveringItem = null;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!isPlaying) return;
      setState(() {
        if (timeLeft > 0) {
          timeLeft--;
        } else {
          _gameOver();
        }
      });
    });
  }

  void _resetGrid() {
    if (!isPlaying) return;
    int currentGridSize = levels[currentLevelIndex].gridSize;
    setState(() {
      grid = List.generate(currentGridSize, (_) => List.filled(currentGridSize, 0));
      placedItems.clear();
      hoveringItem = null;
    });
  }

  void _gameOver() {
    isPlaying = false;
    _timer?.cancel();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Waktu Habis! 😭", style: TextStyle(color: Colors.red)),
        content: const Text("Susunanmu belum sempurna. Coba lagi!"),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _startLevel();
            },
            child: const Text("Ulangi Level"),
          )
        ],
      ),
    );
  }

  // ==========================================
  // ✅ 6. UBAH FUNGSI _levelComplete (INSTANT HIGHSCORE SAVE SAAT MENANG)
  // ==========================================
  void _levelComplete() async { // Buat fungsi ini menjadi ASYNC
    isPlaying = false;
    _timer?.cancel();
    bool isMaxLevel = currentLevelIndex == levels.length - 1;
    int levelJustCompleted = levels[currentLevelIndex].levelNumber;
    int nextLevelToUnlock = levelJustCompleted + 1;

    // --- ✅ INSTANT SAVE DI SINI (SEBELUM DIALOG TAMPIL) ---
    // Jangan menunggu user menekan tombol dialog. Simpan progres sekarang secara asinkron.
    if (!isMaxLevel) {
       // Simpan progress asinkron ke HP (Highscore Logic ada di dalam fungsi ini)
       await _saveHighScore(nextLevelToUnlock);
    } else {
       // Jika tamat level 5 (terakhir), HS tetap 5
       await _saveHighScore(levels.length);
    }
    // --- SELESAI SIMPAN SECARA FISIK ---

    if (!mounted) return; // Pengaman context

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Perfect Fit! 🎉", style: TextStyle(color: Colors.teal)),
        content: Text(isMaxLevel ? "Kamu menyelesaikan tingkat Tersulit!" : "Luar biasa! Lanjut ke Grid yang lebih besar?"),
        actions: [
          ElevatedButton(
            // onPressed tombol dialog tidak perlu async lagi karena progres sudah tersimpan fisik
            onPressed: () {
              Navigator.pop(context);
              if (!isMaxLevel) {
                setState(() {
                   currentLevelIndex++;
                   _startLevel();
                });
              } else {
                setState(() {
                   currentLevelIndex = 0;
                   _startLevel();
                });
              }
            },
            child: Text(isMaxLevel ? "Main Lagi" : "Lanjut Level ${nextLevelToUnlock}"),
          )
        ],
      ),
    );
  }

  bool canPlaceItem(OnsenItem item, int startRow, int startCol) {
    if (!isPlaying) return false;
    int currentGridSize = levels[currentLevelIndex].gridSize;

    for (int r = 0; r < item.shape.length; r++) {
      for (int c = 0; c < item.shape[r].length; c++) {
        if (item.shape[r][c] == 1) { 
          int targetRow = startRow + r;
          int targetCol = startCol + c;
          
          if (targetRow >= currentGridSize || targetCol >= currentGridSize) return false;
          if (grid[targetRow][targetCol] != 0) return false;
        }
      }
    }
    return true;
  }

  void placeItem(OnsenItem item, int startRow, int startCol) {
    setState(() {
      for (int r = 0; r < item.shape.length; r++) {
        for (int c = 0; c < item.shape[r].length; c++) {
          if (item.shape[r][c] == 1) {
            grid[startRow + r][startCol + c] = item.id;
          }
        }
      }
      placedItems.add(PlacedItem(item, startRow, startCol));
      _checkWinCondition();
    });
  }

  void _checkWinCondition() {
    LevelData currentLevel = levels[currentLevelIndex];
    Map<String, int> currentCounts = {};

    for (var placed in placedItems) {
      currentCounts[placed.item.type] = (currentCounts[placed.item.type] ?? 0) + 1;
    }

    bool isWin = true;
    currentLevel.targetCounts.forEach((type, targetCount) {
      if ((currentCounts[type] ?? 0) < targetCount) {
        isWin = false;
      }
    });

    if (isWin) _levelComplete();
  }

  @override
  Widget build(BuildContext context) {
    // ==========================================
    // ✅ 7. UBAH BUILD: TAMPILKAN LOADING JIKA DATA BELUM SIAP SINKRON
    // ==========================================
    if (isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white, // Sesuaikan dengan UI lu
        body: Center(child: CircularProgressIndicator(color: Colors.teal)),
      );
    }
    // --- SELESAI LOADING, TAMPILKAN UI GAME (TETAP SAMA) ---

    LevelData currentLvl = levels[currentLevelIndex];
    int gridSize = currentLvl.gridSize;

    return Scaffold(
      appBar: AppBar(
        title: Text("Level ${currentLvl.levelNumber} - Grid ${gridSize}x${gridSize}"),
        backgroundColor: Colors.teal.shade400,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _resetGrid,
            tooltip: "Kosongkan Onsen",
          )
        ],
      ),
      body: Column(
        children: [
          // HEADER: Timer & Target (Perfect Fit) (TETAP SAMA)
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.white,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.timer, size: 28),
                    const SizedBox(width: 8),
                    Text(
                      "00:${timeLeft.toString().padLeft(2, '0')}",
                      style: TextStyle(
                        fontSize: 28, 
                        fontWeight: FontWeight.bold,
                        color: timeLeft <= 10 ? Colors.red : Colors.black
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: currentLvl.targetCounts.entries.map((entry) {
                    int current = placedItems.where((p) => p.item.type == entry.key).length;
                    bool done = current >= entry.value;
                    String emoji = inventory.firstWhere((i) => i.type == entry.key).emoji;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: done ? Colors.green.shade100 : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: done ? Colors.green : Colors.grey)
                      ),
                      child: Text("$emoji ${entry.key}: $current / ${entry.value}", 
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)
                      ),
                    );
                  }).toList(),
                )
              ],
            ),
          ),
          
          // GRID ONSEN DENGAN FULL-SHAPE SHADOW LOGIC (TETAP SAMA)
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade100,
                    border: Border.all(color: Colors.teal, width: 4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: gridSize,
                    ),
                    itemCount: gridSize * gridSize,
                    itemBuilder: (context, index) {
                      int row = index ~/ gridSize;
                      int col = index % gridSize;
                      int cellValue = grid[row][col];

                      // Kalkulasi posisi Shadow
                      bool isShadow = false;
                      Color? shadowColor;
                      
                      if (hoveringItem != null && hoverR != -1 && hoverC != -1) {
                        int dr = row - hoverR;
                        int dc = col - hoverC;
                        
                        // Cek apakah sel ini merupakan bagian dari bentuk yang sedang di-hover
                        if (dr >= 0 && dr < hoveringItem!.shape.length &&
                            dc >= 0 && dc < hoveringItem!.shape[0].length) {
                          if (hoveringItem!.shape[dr][dc] == 1) {
                            isShadow = true;
                            shadowColor = isHoverValid 
                                ? hoveringItem!.color.withOpacity(0.6) 
                                : Colors.red.withOpacity(0.6); // Merah jika menabrak/out of bounds
                          }
                        }
                      }

                      // Mewarnai grid berdasarkan kondisinya
                      Color cellBgColor = Colors.blue.shade200.withOpacity(0.4);
                      if (cellValue != 0) {
                        cellBgColor = _getColorById(cellValue);
                      } else if (isShadow) {
                        cellBgColor = shadowColor!;
                      }

                      return DragTarget<OnsenItem>(
                        onWillAccept: (item) {
                          if (item != null) {
                            setState(() {
                              hoveringItem = item;
                              hoverR = row;
                              hoverC = col;
                              isHoverValid = canPlaceItem(item, row, col);
                            });
                            return true; // Terima sementara untuk render bayangan
                          }
                          return false;
                        },
                        onLeave: (item) {
                          setState(() {
                            hoveringItem = null;
                            hoverR = -1;
                            hoverC = -1;
                          });
                        },
                        onAccept: (item) {
                          if (canPlaceItem(item, row, col)) {
                            placeItem(item, row, col);
                          }
                          setState(() {
                            hoveringItem = null;
                            hoverR = -1;
                            hoverC = -1;
                          });
                        },
                        builder: (context, candidateData, rejectedData) {
                          return Container(
                            margin: const EdgeInsets.all(1),
                            decoration: BoxDecoration(
                              color: cellBgColor,
                              borderRadius: BorderRadius.circular(4),
                              border: isShadow ? Border.all(color: Colors.white, width: 2) : null,
                            ),
                            child: Center(
                              child: cellValue != 0 
                                  ? Text(_getEmojiById(cellValue), style: TextStyle(fontSize: 24 - (gridSize - 3) * 2.0))
                                  : null,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),

          // INVENTORY SCROLL (TETAP SAMA)
          Container(
            height: 140, 
            color: Colors.brown.shade100,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: inventory.length,
              itemBuilder: (context, index) {
                final item = inventory[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(item.type, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      const SizedBox(height: 8),
                      Draggable<OnsenItem>(
                        data: item,
                        feedback: Material(
                          color: Colors.transparent,
                          child: _buildItemWidget(item, isDragging: true),
                        ),
                        childWhenDragging: Opacity(
                          opacity: 0.3,
                          child: _buildItemWidget(item),
                        ),
                        child: _buildItemWidget(item),
                      ),
                    ],
                  ),
                );
              },
            ),
          )
        ],
      ),
    );
  }

  // --- UI Helpers (TETAP SAMA) ---
  Widget _buildItemWidget(OnsenItem item, {bool isDragging = false}) {
    int rows = item.shape.length;
    int cols = item.shape[0].length;
    double cellSize = isDragging ? 35.0 : 25.0; 

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int r = 0; r < rows; r++)
          Row(
            children: [
              for (int c = 0; c < cols; c++)
                Container(
                  width: cellSize,
                  height: cellSize,
                  margin: const EdgeInsets.all(1),
                  decoration: BoxDecoration(
                    color: item.shape[r][c] == 1 ? item.color : Colors.transparent, 
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Center(
                    child: item.shape[r][c] == 1 
                        ? Text(item.emoji, style: TextStyle(fontSize: isDragging ? 18 : 14))
                        : null,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Color _getColorById(int id) => inventory.firstWhere((item) => item.id == id, orElse: () => inventory[0]).color;
  String _getEmojiById(int id) => inventory.firstWhere((item) => item.id == id, orElse: () => inventory[0]).emoji;
}