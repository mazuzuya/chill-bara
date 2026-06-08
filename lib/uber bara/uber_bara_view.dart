import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:math';


class CrocEntity {
  int row;
  int col;
  final int length;
  final int direction; // 1 (Kanan), -1 (Kiri)
  final int speedDelay; // Semakin kecil, semakin cepat (berdasarkan tick)
  int tickCounter = 0;

  CrocEntity({
    required this.row,
    required this.col,
    required this.length,
    required this.direction,
    required this.speedDelay,
  });
}

class UberLevel {
  final int level;
  final int targetScore;
  final List<CrocEntity> crocs;

  UberLevel(this.level, this.targetScore, this.crocs);
}

// ==========================================
// MAIN GAME STATE
// ==========================================

class CrocodileUberScreen extends StatefulWidget {
  const CrocodileUberScreen({super.key});

  @override
  State<CrocodileUberScreen> createState() => _CrocodileUberScreenState();
}

class _CrocodileUberScreenState extends State<CrocodileUberScreen> {
  // Pengaturan Grid (Tetap untuk semua level agar proporsional di layar)
  final int rows = 12; // 0 = Finish (Atas), 1-10 = Sungai, 11 = Start (Bawah)
  final int cols = 9;  // Lebar sungai

  // Posisi Capybara
  int capyR = 11;
  int capyC = 4;

  // Game System
  Timer? _gameTimer;
  int _globalTick = 0;
  bool isPlaying = false;
  int currentLevelIndex = 0;
  int score = 0;

  // Entitas yang aktif
  List<CrocEntity> currentCrocs = [];

  // Definisi Level (Makin lama buaya makin padat & cepat)
  late List<UberLevel> levels;

  @override
  void initState() {
    super.initState();
    _initLevels();
    _startLevel();
  }

  void _initLevels() {
    // Membuat rute buaya secara dinamis agar kodingan tidak kepanjangan nulis manual
    levels = [
      // LEVEL 1: Santai, buaya lambat dan jaraknya jauh
      UberLevel(1, 100, [
        CrocEntity(row: 9, col: 0, length: 3, direction: 1, speedDelay: 4),
        CrocEntity(row: 8, col: 5, length: 2, direction: -1, speedDelay: 5),
        CrocEntity(row: 7, col: 2, length: 3, direction: 1, speedDelay: 3),
        CrocEntity(row: 5, col: 8, length: 4, direction: -1, speedDelay: 4),
        CrocEntity(row: 4, col: 1, length: 2, direction: 1, speedDelay: 3),
        CrocEntity(row: 2, col: 6, length: 3, direction: -1, speedDelay: 4),
      ]),
      // LEVEL 2: Mulai padat
      UberLevel(2, 250, [
        CrocEntity(row: 10, col: 2, length: 2, direction: 1, speedDelay: 3),
        CrocEntity(row: 9, col: 7, length: 3, direction: -1, speedDelay: 3),
        CrocEntity(row: 8, col: 0, length: 2, direction: 1, speedDelay: 2), // Cepat!
        CrocEntity(row: 8, col: 5, length: 2, direction: 1, speedDelay: 2),
        CrocEntity(row: 6, col: 4, length: 4, direction: -1, speedDelay: 4),
        CrocEntity(row: 5, col: 0, length: 3, direction: 1, speedDelay: 3),
        CrocEntity(row: 4, col: 6, length: 2, direction: -1, speedDelay: 2),
        CrocEntity(row: 3, col: 1, length: 3, direction: 1, speedDelay: 3),
        CrocEntity(row: 2, col: 8, length: 3, direction: -1, speedDelay: 2),
        CrocEntity(row: 1, col: 0, length: 2, direction: 1, speedDelay: 1), // Ngebut
      ]),
      // LEVEL 3: Sungai Kematian (Hardcore)
      UberLevel(3, 500, [
        for (int r = 1; r <= 10; r++) ...[
          CrocEntity(
            row: r,
            col: r % 2 == 0 ? 0 : 6,
            length: r % 3 == 0 ? 4 : 2,
            direction: r % 2 == 0 ? 1 : -1,
            speedDelay: (r % 3) + 1, // Speed random 1 - 3
          ),
          if (r % 2 != 0) // Tambah buaya kedua di baris ganjil
            CrocEntity(
              row: r,
              col: 1,
              length: 2,
              direction: -1,
              speedDelay: (r % 3) + 1,
            ),
        ]
      ]),
    ];
  }

  void _startLevel() {
    _gameTimer?.cancel();
    UberLevel lvl = levels[currentLevelIndex];
    
    setState(() {
      capyR = rows - 1; // Kembali ke start
      capyC = cols ~/ 2; // Di tengah
      
      // Deep copy entitas buaya agar posisinya bisa di-reset
      currentCrocs = lvl.crocs.map((c) => CrocEntity(
        row: c.row, col: c.col, length: c.length, 
        direction: c.direction, speedDelay: c.speedDelay
      )).toList();
      
      isPlaying = true;
      _globalTick = 0;
    });

    // GAME LOOP: Berjalan setiap 100 milidetik (0.1 Detik)
    _gameTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!isPlaying) return;
      _gameTick();
    });
  }

  // ==========================================
  // CORE LOGIC: Sistem Gerak & Tabrakan Matriks
  // ==========================================
  void _gameTick() {
    setState(() {
      _globalTick++;
      bool capyMovedByCroc = false;

      // 1. Update Posisi Semua Buaya
      for (var croc in currentCrocs) {
        croc.tickCounter++;
        
        // Cek apakah sudah waktunya buaya ini bergerak (berdasarkan speedDelay-nya)
        if (croc.tickCounter >= croc.speedDelay) {
          croc.tickCounter = 0;
          
          // Cek apakah Capybara sedang MENUNGGANGI buaya ini sebelum buaya bergerak
          if (capyR == croc.row && capyC >= croc.col && capyC < croc.col + croc.length) {
            capyC += croc.direction; // Bawa Capybara pergi!
            capyMovedByCroc = true;
          }

          // Majukan buaya
          croc.col += croc.direction;

          // LOGIC INFINITE LOOP: Jika buaya keluar layar, munculkan lagi dari ujung yang berlawanan
          if (croc.direction == 1 && croc.col >= cols) {
            croc.col = -croc.length; 
          } else if (croc.direction == -1 && croc.col + croc.length - 1 < 0) {
            croc.col = cols;
          }
        }
      }

      // 2. Cek Kematian (Kondisi Kalah)
      _checkCollisions();
    });
  }

  void _checkCollisions() {
    // 1. Cek apakah Capybara keluar dari layar (terbawa buaya terlalu jauh)
    if (capyC < 0 || capyC >= cols) {
      _triggerGameOver("Hanyut! Capy terbawa arus sampai ke laut.");
      return;
    }

    // 2. Cek apakah Capybara berada di sungai (baris 1 s/d 10)
    if (capyR > 0 && capyR < rows - 1) {
      bool isSafe = false;
      // Loop untuk melihat apakah koordinat Capy bersinggungan dengan buaya mana pun
      for (var croc in currentCrocs) {
        if (capyR == croc.row && capyC >= croc.col && capyC < croc.col + croc.length) {
          isSafe = true;
          break;
        }
      }
      
      // Jika di sungai tapi TIDAK di atas buaya = Tenggelam!
      if (!isSafe) {
        _triggerGameOver("Blup blup blup... Capy kecebur sungai!");
      }
    }

    // 3. Cek Kemenangan (Sampai di baris 0)
    if (capyR == 0) {
      _triggerWin();
    }
  }

  // ==========================================
  // CONTROLS LOGIC: Tap di Sekitar
  // ==========================================
  void _handleGridTap(int tappedR, int tappedC) {
    if (!isPlaying) return;

    // Menghitung jarak grid yang di-tap dengan posisi Capy saat ini
    int diffR = (tappedR - capyR).abs();
    int diffC = (tappedC - capyC).abs();

    // Pastikan tap HANYA di sebelah (Atas, Bawah, Kiri, Kanan)
    if ((diffR == 1 && diffC == 0) || (diffR == 0 && diffC == 1)) {
      setState(() {
        capyR = tappedR;
        capyC = tappedC;
        score += 5; // Poin tiap jalan
      });
      _checkCollisions(); // Langsung cek agar tidak delay nunggu timer
    }
  }

  // ==========================================
  // POPUP ALERT
  // ==========================================
  void _triggerGameOver(String reason) {
    isPlaying = false;
    _gameTimer?.cancel();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.red.shade50,
        title: const Text("Game Over! 😭", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        content: Text(reason),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => score = 0); // Reset skor
              _startLevel();
            },
            child: const Text("Coba Lagi Level Ini"),
          )
        ],
      ),
    );
  }

  void _triggerWin() {
    isPlaying = false;
    _gameTimer?.cancel();
    score += levels[currentLevelIndex].targetScore; // Bonus menyelesaikan level
    
    bool isTamat = currentLevelIndex == levels.length - 1;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.green.shade50,
        title: const Text("Berhasil Menyeberang! 🎉", style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold)),
        content: Text(isTamat ? "Kamu telah menaklukkan semua sungai!" : "Lanjut ke sungai yang buayanya lebih buas?"),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              if (isTamat) {
                setState(() {
                  currentLevelIndex = 0;
                  score = 0;
                });
                _startLevel();
              } else {
                setState(() => currentLevelIndex++);
                _startLevel();
              }
            },
            child: Text(isTamat ? "Main dari Awal" : "Lanjut Level ${currentLevelIndex + 2}"),
          )
        ],
      ),
    );
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    super.dispose();
  }

  // ==========================================
  // RENDER UI: GridView Dinamis
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Level ${currentLevelIndex + 1} | Uber Score: $score"),
        backgroundColor: const Color(0xFF16A085),
      ),
      body: Center(
        child: AspectRatio(
          // Menjaga rasio grid agar selalu proporsional dan tidak lonjong
          aspectRatio: cols / rows,
          child: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.brown.shade800, width: 6),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 10)]
            ),
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                childAspectRatio: 1.0,
              ),
              itemCount: rows * cols,
              itemBuilder: (context, index) {
                int r = index ~/ cols;
                int c = index % cols;
                
                // 1. Tentukan Jenis Lahan (Tanah Aman atau Sungai)
                bool isSafeZone = (r == 0 || r == rows - 1);
                
                // Efek air sungai mengalir (animasi warna berdasarkan _globalTick & baris)
                Color waterColor = r % 2 == 0 
                  ? (_globalTick % 4 < 2 ? Colors.blue.shade400 : Colors.blue.shade500)
                  : (_globalTick % 4 >= 2 ? Colors.blue.shade400 : Colors.blue.shade500);
                  
                Color cellBg = isSafeZone ? Colors.lightGreen.shade400 : waterColor;
                String cellContent = "";
                Color contentColor = Colors.transparent;
                
                // 2. Render Buaya di atas air
                if (!isSafeZone) {
                  for (var croc in currentCrocs) {
                    if (r == croc.row && c >= croc.col && c < croc.col + croc.length) {
                      cellBg = Colors.green.shade800; // Kulit buaya
                      
                      // Gambar Kepala Buaya berdasarkan Arah Gerak
                      if (croc.direction == 1 && c == croc.col + croc.length - 1) {
                        cellContent = "🐊"; // Kepala hadap Kanan
                      } else if (croc.direction == -1 && c == croc.col) {
                        cellContent = "🐊"; // Kepala hadap Kiri (pakai emoji yang sama, di flutter susah di-flip tanpa transform)
                      } else {
                        cellContent = "🟩"; // Badan Buaya
                      }
                      break; // Jangan tumpuk render buaya
                    }
                  }
                }

                // 3. Render Capybara (Selalu di atas segalanya)
                bool isCapyHere = (r == capyR && c == capyC);
                
                // 4. Highlight Indikator Kotak yang bisa di-tap (atas, bawah, kiri, kanan)
                int diffR = (r - capyR).abs();
                int diffC = (c - capyC).abs();
                bool isTapTarget = isPlaying && ((diffR == 1 && diffC == 0) || (diffR == 0 && diffC == 1));

                return GestureDetector(
                  onTap: () => _handleGridTap(r, c),
                  child: Container(
                    decoration: BoxDecoration(
                      color: cellBg,
                      border: Border.all(
                        color: isTapTarget ? Colors.yellow.withOpacity(0.5) : Colors.black12, 
                        width: isTapTarget ? 2 : 1
                      ),
                      // Tambah tekstur rumput di area aman
                      image: isSafeZone ? const DecorationImage(
                        image: AssetImage('assets/grass.png'), // Opsional kalau ada aset
                        fit: BoxFit.cover, opacity: 0.1
                      ) : null,
                    ),
                    child: Center(
                      child: Text(
                        isCapyHere ? "🐹" : cellContent,
                        style: TextStyle(
                          fontSize: isCapyHere ? 26 : 20, 
                          // Capybara berkedip panik saat di sungai (sedikit animasi teks)
                          shadows: (isCapyHere && !isSafeZone) 
                              ? [Shadow(color: Colors.white, blurRadius: _globalTick % 2 == 0 ? 10 : 0)] 
                              : null,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
      // Bantuan tombol arah di bawah untuk UX tambahan (jika layar terlalu sempit untuk tap)
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        color: const Color(0xFF34495E),
        child: const Text(
          "PANDUAN: Tap kotak di Atas, Bawah, Kiri, atau Kanan Capybara untuk melompat!",
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}