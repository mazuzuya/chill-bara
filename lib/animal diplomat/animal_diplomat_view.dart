import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Buat Haptic Feedback
import 'dart:ui'; // Buat ImageFilter (Blur)

// ==========================================
// MODEL DATA & LOGIKA RELASI (Dipertahankan)
// ==========================================
enum AnimalType { empty, capybara, leopard, pelican, croc, dog, monkey, rock }

class DiplomatLevel {
  final int level;
  final int capyQuota;
  final List<List<AnimalType>> boardLayout;

  DiplomatLevel(this.level, this.capyQuota, this.boardLayout);
}

class TileState {
  AnimalType type;
  bool isAngry;
  bool isChill;
  
  TileState({required this.type, this.isAngry = false, this.isChill = false});
}

// ==========================================
// MAIN GAME STATE
// ==========================================
class AnimalDiplomatScreen extends StatefulWidget {
  const AnimalDiplomatScreen({super.key});

  @override
  State<AnimalDiplomatScreen> createState() => _AnimalDiplomatScreenState();
}

class _AnimalDiplomatScreenState extends State<AnimalDiplomatScreen> {
  // Peta Permusuhan (Sama kayak logic lu, ini udah bener)
  final Map<AnimalType, List<AnimalType>> enemies = {
    AnimalType.leopard: [AnimalType.pelican, AnimalType.monkey],
    AnimalType.pelican: [AnimalType.leopard, AnimalType.dog],
    AnimalType.croc: [AnimalType.dog, AnimalType.monkey],
    AnimalType.dog: [AnimalType.croc, AnimalType.pelican],
    AnimalType.monkey: [AnimalType.leopard, AnimalType.croc],
  };

  late List<List<TileState>> grid;
  int rows = 0;
  int cols = 0;
  
  int currentLevelIndex = 0;
  late int capysLeft;
  int totalAngry = 0;
  bool isLevelComplete = false;

  late List<DiplomatLevel> levels;

  @override
  void initState() {
    super.initState();
    _initLevels();
    _loadLevel(currentLevelIndex);
  }

  void _initLevels() {
    // DESAIN LEVEL: Gue tweak dikit biar kerasa mekanisme "Aura Lurus"
    levels = [
      // LEVEL 1: P & L konflik di pojok. Capy harus ditaruh jauh biar auranya nembak.
      DiplomatLevel(1, 1, [
        [AnimalType.rock, AnimalType.pelican, AnimalType.empty, AnimalType.rock, AnimalType.leopard],
        [AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty],
        [AnimalType.rock, AnimalType.rock, AnimalType.rock, AnimalType.rock, AnimalType.rock],
      ]),
      
      // LEVEL 2: Dua konflik horizontal. Butuh 1 Capy di titik potong Aura lurus.
      DiplomatLevel(2, 1, [
        [AnimalType.croc, AnimalType.empty, AnimalType.dog, AnimalType.empty, AnimalType.empty],
        [AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty],
        [AnimalType.leopard, AnimalType.empty, AnimalType.monkey, AnimalType.empty, AnimalType.empty],
        [AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty],
      ]),
      
      // LEVEL 3: Rock Maze. Aura ketutup batu. (Grid Luasin)
      DiplomatLevel(3, 2, [
        [AnimalType.dog, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.pelican],
        [AnimalType.empty, AnimalType.rock, AnimalType.rock, AnimalType.rock, AnimalType.rock, AnimalType.empty, AnimalType.empty],
        [AnimalType.empty, AnimalType.rock, AnimalType.leopard, AnimalType.empty, AnimalType.monkey, AnimalType.rock, AnimalType.empty],
        [AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty, AnimalType.empty],
      ]),
    ];
  }

  void _loadLevel(int index) {
    HapticFeedback.mediumImpact(); // Feel game
    DiplomatLevel lvl = levels[index];
    rows = lvl.boardLayout.length;
    cols = lvl.boardLayout[0].length;
    capysLeft = lvl.capyQuota;
    isLevelComplete = false;

    grid = List.generate(rows, (r) => List.generate(cols, (c) {
      return TileState(type: lvl.boardLayout[r][c]);
    }));

    _evaluateBoard();
  }

  // ==========================================
  // CORE LOGIC: "The Ultimate Diplomat" (Bikin SUSAH)
  // ==========================================
  void _evaluateBoard() {
    // 1. Reset Status Emosi
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        grid[r][c].isChill = false;
        grid[r][c].isAngry = false;
      }
    }

    // 2. Mekanisme Baru: Aura Capybara Lurus Tembus (Cross Aura)
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (grid[r][c].type == AnimalType.capybara) {
          grid[r][c].isChill = true; 
          
          // Aura Lurus: Ke Atas, Bawah, Kiri, Kanan sampai mentok Rock atau Ujung Grid
          _spreadAura(r, c, -1, 0); // Atas
          _spreadAura(r, c, 1, 0);  // Bawah
          _spreadAura(r, c, 0, -1); // Kiri
          _spreadAura(r, c, 0, 1);  // Kanan
        }
      }
    }

    // 3. Hitung Ketegangan (Tension) (Dipertahankan)
    int newAngryCount = 0;
    List<List<int>> directions = [[-1, 0], [1, 0], [0, -1], [0, 1]]; 

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        TileState current = grid[r][c];
        
        if (current.type != AnimalType.empty && 
            current.type != AnimalType.rock && 
            current.type != AnimalType.capybara &&
            !current.isChill) {
              
          for (var dir in directions) {
            int nr = r + dir[0];
            int nc = c + dir[1];
            if (nr >= 0 && nr < rows && nc >= 0 && nc < cols) {
              TileState neighbor = grid[nr][nc];
              
              if (enemies[current.type]?.contains(neighbor.type) == true && !neighbor.isChill) {
                current.isAngry = true;
                neighbor.isAngry = true;
                HapticFeedback.selectionClick(); // Getar kecil pas konflik ketemu
              }
            }
          }
        }
      }
    }

    // 4. Update UI
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (grid[r][c].isAngry) newAngryCount++;
      }
    }

    setState(() {
      totalAngry = newAngryCount;
    });

    // 5. Cek Menang
    if (newAngryCount == 0 && capysLeft >= 0 && !isLevelComplete) {
      isLevelComplete = true;
      Future.delayed(const Duration(milliseconds: 600), _showWinDialog);
    }
  }

  void _spreadAura(int startR, int startC, int dirR, int dirC) {
    int curR = startR + dirR;
    int curC = startC + dirC;

    while (curR >= 0 && curR < rows && curC >= 0 && curC < cols) {
      if (grid[curR][curC].type == AnimalType.rock) {
        break; // Aura terhenti oleh batu
      }
      
      // Semua kotak kosong atau berisi hewan (kecuali Capy lain/Batu) kena Chill
      if (grid[curR][curC].type != AnimalType.capybara) {
         grid[curR][curC].isChill = true;
      }
      
      curR += dirR;
      curC += dirC;
    }
  }

  void _handleTap(int r, int c) {
    if (isLevelComplete) return;

    setState(() {
      // Taruh Capybara
      if (grid[r][c].type == AnimalType.empty && capysLeft > 0) {
        HapticFeedback.lightImpact();
        grid[r][c].type = AnimalType.capybara;
        capysLeft--;
      } 
      // Cabut Capybara (Undo)
      else if (grid[r][c].type == AnimalType.capybara) {
        HapticFeedback.selectionClick();
        grid[r][c].type = AnimalType.empty;
        capysLeft++;
      }
    });

    _evaluateBoard();
  }

  void _showWinDialog() {
    HapticFeedback.vibrate(); // Sukses besar
    bool isTamat = currentLevelIndex == levels.length - 1;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => BackdropFilter( // UI Premium: Blur background
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: AlertDialog(
          backgroundColor: const Color(0xFF2D2D30).withOpacity(0.9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), ),
          title: const Text("DAMAI SEJAHTERA! 😎", textAlign: TextAlign.center, style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 24)),
          content: Text(
            isTamat ? "Gila bre, lu emang Master Diplomat sejati! Hewan-hewan pada chill permanen." : "Misi sukses. Konflik diredam. Lanjut level berikutnya?",
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amberAccent,
                foregroundColor: Colors.brown,
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(context);
                if (isTamat) {
                  setState(() => currentLevelIndex = 0);
                } else {
                  setState(() => currentLevelIndex++);
                }
                _loadLevel(currentLevelIndex);
              },
              child: Text(isTamat ? "Main dari Awal" : "GAS LEVEL ${currentLevelIndex + 2}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            )
          ],
        ),
      ),
    );
  }

  // ==========================================
  // RENDER UI: Premium Game Style
  // ==========================================
  @override
  Widget build(BuildContext context) {
    DiplomatLevel currentLvl = levels[currentLevelIndex];

    return Scaffold(
      // Pake Stack biar bisa naruh background texture
      body: Stack(
        children: [
          // 1. Background Texture (Rumput/Tanah gelap)
          Container(
            decoration: const BoxDecoration(
              image: DecorationImage(
                // Ganti dengan asset gambar rumput lu nanti
                image: NetworkImage('https://www.transparenttextures.com/patterns/dark-dotted-2.png'), 
                repeat: ImageRepeat.repeat,
                opacity: 0.1,
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF2C3E50), Color(0xFF1A1A1D)],
              ),
            ),
          ),
          
          // 2. Game Content
          SafeArea(
            child: Column(
              children: [
                // Premium Header (Glassmorphism style)
                _buildPremiumHeader(currentLvl),
                
                const SizedBox(height: 10),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24.0),
                  child: Text(
                    "Mekanisme Baru: Aura Capybara Lurus Tembus Grid!\nHewan berantem ga bisa ditenangin kalau nempel langsung.",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.white60, fontWeight: FontWeight.w400),
                  ),
                ),

                // Game Grid (Center & Responsive)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: AspectRatio(
                        aspectRatio: cols / rows,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05), // Glass grid
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white12, width: 1),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 10))],
                          ),
                          child: GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              childAspectRatio: 1.0,
                              crossAxisSpacing: 4,
                              mainAxisSpacing: 4,
                            ),
                            itemCount: rows * cols,
                            itemBuilder: (context, index) {
                              int r = index ~/ cols;
                              int c = index % cols;
                              TileState tile = grid[r][c];

                              return _buildGameTile(r, c, tile);
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                
                // Footer hint
                Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(12)),
                  child: const Text("💡 Tips: Gunakan Batu (🪨) untuk memblokir aura jika perlu efisiensi.", style: TextStyle(color: Colors.white70, fontSize: 12)),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumHeader(DiplomatLevel currentLvl) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05), // Glassmorphism
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white12, width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("MASTER DIPLOMAT", style: TextStyle(fontSize: 10, color: Colors.amberAccent.withOpacity(0.8), fontWeight: FontWeight.w800, letterSpacing: 1)),
              Text("Level ${currentLvl.level}", style: const TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
          Row(
            children: [
              _buildStatusItem("🐹", "$capysLeft", Colors.amberAccent),
              const SizedBox(width: 15),
              _buildStatusItem("💢", "$totalAngry", Colors.redAccent),
              const SizedBox(width: 10),
               IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                onPressed: () => _loadLevel(currentLevelIndex),
              )
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusItem(String icon, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withOpacity(0.5), width: 1),
      ),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 6),
          Text(value, style: TextStyle(fontSize: 18, color: color, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildGameTile(int r, int c, TileState tile) {
    String emoji = "";
    Color overlayColor = Colors.transparent;
    List<BoxShadow> shadows = [];
    
    // Ganti Emojis (Nanti pake Image.asset)
    switch (tile.type) {
      case AnimalType.leopard: emoji = "🐆"; break;
      case AnimalType.pelican: emoji = "🦆"; break;
      case AnimalType.croc: emoji = "🐊"; break;
      case AnimalType.dog: emoji = "🐕"; break;
      case AnimalType.monkey: emoji = "🐒"; break;
      case AnimalType.rock: emoji = "🪨"; break;
      case AnimalType.capybara: emoji = "🐹"; break; // Diplomat utama
      case AnimalType.empty: emoji = ""; break;
    }

    // Tampilan berdasarkan Status (UI Premium: Glow effect)
    if (tile.type == AnimalType.capybara) {
      overlayColor = Colors.amber.withOpacity(0.3);
      shadows = [const BoxShadow(color: Colors.amberAccent, blurRadius: 10, spreadRadius: 1)];
    } else if (tile.isAngry) {
      overlayColor = Colors.red.withOpacity(0.4);
      shadows = [BoxShadow(color: Colors.redAccent.withOpacity(0.7), blurRadius: 15, spreadRadius: 2)];
    } else if (tile.isChill && tile.type != AnimalType.empty && tile.type != AnimalType.rock) {
      // Kotak hijau transparan pas Chill
      overlayColor = Colors.greenAccent.withOpacity(0.2); 
    }

    return GestureDetector(
      onTap: () => _handleTap(r, c),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          // Kotak kosong abu-abu gelap
          color: tile.type == AnimalType.empty ? Colors.white.withOpacity(0.03) : Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: tile.type == AnimalType.capybara ? Colors.amberAccent : 
                   tile.isAngry ? Colors.redAccent :
                   Colors.white.withOpacity(0.05),
            width: tile.isAngry || tile.type == AnimalType.capybara ? 2 : 1,
          ),
          boxShadow: shadows,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Visualisasi Aura pas kotak kosong kena Chill (Hint buat user)
            if (tile.type == AnimalType.empty && tile.isChill)
              Container(
                margin: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.greenAccent.withOpacity(0.1), shape: BoxShape.circle),
              ),
              
            // Emojis (Gedein biar jelas)
            AnimatedScale(
              scale: tile.isAngry ? 1.2 : 1.0, // Membesar pas marah
              duration: const Duration(milliseconds: 300),
              child: Text(emoji, style: const TextStyle(fontSize: 32)),
            ),
            
            // Efek Overlay pas Marah/Capy (💢/✨)
            if (tile.isAngry)
              const Positioned(top: 2, right: 2, child: Text("💢", style: TextStyle(fontSize: 14))),
            if (tile.type == AnimalType.capybara)
              const Positioned(top: 2, right: 2, child: Text("✨", style: TextStyle(fontSize: 14))),
          ],
        ),
      ),
    );
  }
}