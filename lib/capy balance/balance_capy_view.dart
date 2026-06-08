import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; 
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart'; 
import 'dart:async';
import 'dart:math';
import 'dart:ui'; 

// ==========================================
// MODEL DATA PREMIUM ASSET (EXTREME WEIGHTS)
// ==========================================
enum ItemType { empty, rumput, biji, jeruk, nanas, labu, duck, babyCapy }
enum DisasterEvent { none, tornado, eruption, thunderstorm }

class BalanceItem {
  final ItemType type;
  final int weight;
  final String imagePath; 

  BalanceItem({required this.type, required this.weight, required this.imagePath});

  factory BalanceItem.empty() => BalanceItem(type: ItemType.empty, weight: 0, imagePath: "");
  factory BalanceItem.rumput() => BalanceItem(type: ItemType.rumput, weight: 1, imagePath: "assets/images/balance/rumput.png");
  factory BalanceItem.biji() => BalanceItem(type: ItemType.biji, weight: 2, imagePath: "assets/images/balance/biji.png");
  factory BalanceItem.jeruk() => BalanceItem(type: ItemType.jeruk, weight: 4, imagePath: "assets/images/balance/jeruk.png");
  factory BalanceItem.nanas() => BalanceItem(type: ItemType.nanas, weight: 8, imagePath: "assets/images/balance/nanas.png");
  factory BalanceItem.labu() => BalanceItem(type: ItemType.labu, weight: 10, imagePath: "assets/images/balance/labu.png");
  factory BalanceItem.duck() => BalanceItem(type: ItemType.duck, weight: 12, imagePath: "assets/images/balance/duck.png");
  factory BalanceItem.babyCapy() => BalanceItem(type: ItemType.babyCapy, weight: 15, imagePath: "assets/images/balance/baby_capy.png");
}

// ==========================================
// MAIN GAME STATE
// ==========================================
class ZenBalanceScreen extends StatefulWidget {
  const ZenBalanceScreen({super.key});

  @override
  State<ZenBalanceScreen> createState() => _ZenBalanceScreenState();
}

class _ZenBalanceScreenState extends State<ZenBalanceScreen> {
  int rows = 3;
  int cols = 3;
  List<List<BalanceItem>> grid = [];

  int level = 1;
  final int maxLevel = 50;
  int highScore = 1;
  
  Timer? _gameTimer;
  int timeLeft = 0;
  bool isPlaying = false;
  
  int currentWind = 0; 
  int currentBalance = 0; 
  int maxTolerance = 18; 

  DisasterEvent activeEvent = DisasterEvent.none;
  int eventDirectionLock = 1; 
  int tornadoToggle = 1; 

  final Random rng = Random();
  bool _isSwiping = false;

  // === AUDIO STATE ===
  bool _isAudioOn = true;
  final AudioPlayer _bgmPlayer = AudioPlayer(); 

 @override
void initState() {
  super.initState();
  _initAudioContext();
  _loadGameData(); // Cukup panggil ini saja
}

  @override
  void dispose() {
    _gameTimer?.cancel();
    _bgmPlayer.stop();
    _bgmPlayer.dispose();
    super.dispose();
  }

  Future<void> _initAudioContext() async {
    await AudioPlayer.global.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: true,
        audioMode: AndroidAudioMode.normal,
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.game,
        audioFocus: AndroidAudioFocus.none, 
      ),
    ));
  }

 Future<void> _loadGameData() async {
  final prefs = await SharedPreferences.getInstance();
  
  // 1. Ambil data secara lokal terlebih dahulu
  int savedHighScore = prefs.getInt('zen_balance_highscore') ?? 1;
  bool audioEnabled = prefs.getBool('audio_enabled') ?? true;

  setState(() {
    highScore = savedHighScore;
    _isAudioOn = audioEnabled;
    
    // 2. JALANKAN LEVEL DI SINI SETELAH HIGHSCORE DIKETAHUI
    // REKOMENDASI: Jalankan 'savedHighScore' agar pemain melanjutkan dari level terakhirnya.
    // Jika ingin selalu mulai dari level 1 setiap buka game, ubah saja menjadi _startProceduralLevel(1);
    _startProceduralLevel(savedHighScore); 
  });

  if (_isAudioOn) {
    _bgmPlayer.setReleaseMode(ReleaseMode.loop);
    _bgmPlayer.play(AssetSource('audio/balance/bgm.mp3'));
  }
}

 Future<void> _saveHighScore(int score) async {
    final prefs = await SharedPreferences.getInstance();
    
    // Simpan ke dua variabel (satu untuk internal game, satu untuk Setting UI)
    await prefs.setInt('zen_balance_highscore', score);
    await prefs.setInt('level_balance', score); 
    
    // Debug print untuk membuktikan datanya masuk
    print("LOG DEBUG: Highscore Balance tersimpan -> $score");
  }
  Future<void> _playSound(String fileName) async {
    if (_isAudioOn) {
      final sfxPlayer = AudioPlayer();
      await sfxPlayer.play(AssetSource('audio/balance/$fileName'));
      sfxPlayer.onPlayerComplete.listen((_) {
        sfxPlayer.dispose();
      });
    }
  }

  // ==========================================
  // CORE GAME LOGIC
  // ==========================================
  void _startProceduralLevel(int targetLevel) {
    _gameTimer?.cancel();

    setState(() {
      level = targetLevel;
      isPlaying = true;
      currentWind = 0;
      currentBalance = 0;
      activeEvent = DisasterEvent.none;
      
      if (level > highScore) {
        highScore = level;
        _saveHighScore(highScore);
      }

      if (level < 5) { cols = 3; rows = 3; }
      else if (level < 10) { cols = 3; rows = 4; } 
      else if (level < 20) { cols = 4; rows = 4; } 
      else if (level < 35) { cols = 4; rows = 5; }
      else { cols = 4; rows = 6; } 

      maxTolerance = (cols * rows * 4) + (level * 2); 
      timeLeft = 20 + (level * 1); 
      
      int maxWindIntensity = 15 + (level ~/ 2); 

      int totalSlots = rows * cols;
      int emptySlots = 5 + (level ~/ 6); 
      if (emptySlots >= totalSlots - 2) emptySlots = totalSlots - 3; 
      int itemsCount = totalSlots - emptySlots;

      List<BalanceItem> itemsToPlace = [];
      
      int heavyItemCount = 0; 
      int maxHeavyItems = (level < 15) ? 1 : (level < 30) ? 2 : 3;

      for (int i = 0; i < itemsCount; i++) {
        int rand = rng.nextInt(100);
        
        if (level < 5) {
          if (rand < 40) itemsToPlace.add(BalanceItem.rumput());
          else if (rand < 80) itemsToPlace.add(BalanceItem.biji());
          else itemsToPlace.add(BalanceItem.jeruk());
        } 
        else if (level < 15) {
          if (rand < 30) itemsToPlace.add(BalanceItem.biji());
          else if (rand < 60) itemsToPlace.add(BalanceItem.jeruk());
          else if (rand < 85) itemsToPlace.add(BalanceItem.nanas());
          else {
            if (heavyItemCount < maxHeavyItems) {
              itemsToPlace.add(BalanceItem.labu());
              heavyItemCount++;
            } else {
              itemsToPlace.add(BalanceItem.jeruk());
            }
          }
        } 
        else if (level < 30) {
          if (rand < 25) itemsToPlace.add(BalanceItem.jeruk());
          else if (rand < 55) itemsToPlace.add(BalanceItem.nanas());
          else if (rand < 80) {
            if (heavyItemCount < maxHeavyItems) {
              itemsToPlace.add(BalanceItem.labu());
              heavyItemCount++;
            } else {
              itemsToPlace.add(BalanceItem.nanas());
            }
          } else {
            if (heavyItemCount < maxHeavyItems) {
              itemsToPlace.add(BalanceItem.duck());
              heavyItemCount++;
            } else {
              itemsToPlace.add(BalanceItem.jeruk());
            }
          }
        } 
        else {
          if (rand < 30) itemsToPlace.add(BalanceItem.nanas());
          else if (rand < 60) {
            if (heavyItemCount < maxHeavyItems) {
              itemsToPlace.add(BalanceItem.labu());
              heavyItemCount++;
            } else {
              itemsToPlace.add(BalanceItem.nanas());
            }
          } else if (rand < 85) {
            if (heavyItemCount < maxHeavyItems) {
              itemsToPlace.add(BalanceItem.duck());
              heavyItemCount++;
            } else {
              itemsToPlace.add(BalanceItem.nanas());
            }
          } else {
            itemsToPlace.add(BalanceItem.babyCapy()); 
          }
        }
      }

      grid = List.generate(rows, (r) => List.generate(cols, (c) => BalanceItem.empty()));
      List<int> availableSlots = List.generate(totalSlots, (index) => index);
      availableSlots.shuffle();
      
      for (int i = 0; i < itemsToPlace.length; i++) {
        int slot = availableSlots[i];
        grid[slot ~/ cols][slot % cols] = itemsToPlace[i];
      }

      _calculateBalance();

      int tickCount = 0;
      eventDirectionLock = rng.nextBool() ? 1 : -1; 
      
      // =======================================================
      // VARIABEL PENGATUR DURASI & FREKUENSI BENCANA
      // =======================================================
      bool hasMajorDisaster = false; 
      int disasterDurationLeft = 0; 

      _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!isPlaying) return;

        setState(() {
          timeLeft--;
          tickCount++;

          if (timeLeft <= 5) {
            // Badai terkunci (FROZEN) saat sisa 5 detik. currentWind mempertahankan posisinya.
          } else {
            // === LOGIKA BADAI BERDASARKAN LEVEL ===
            
            if (level < 20) {
              // LEVEL 1 - 19: HANYA 1x BENCANA BESAR, SISANYA SEPOI-SEPOI
              
              if (!hasMajorDisaster && timeLeft <= 15 && rng.nextDouble() < 0.25) {
                // Berpeluang memicu bencana jika belum pernah terjadi dan waktu < 15
                hasMajorDisaster = true;
                disasterDurationLeft = 5; // Bencana terjadi selama 5 detik lalu hilang
                _triggerRandomDisaster();
              } else if (!hasMajorDisaster && timeLeft == 8) {
                // Paksa terjadi di sisa 8 detik jika belum terpicu sama sekali
                hasMajorDisaster = true;
                disasterDurationLeft = 5;
                _triggerRandomDisaster();
              }
              
              if (disasterDurationLeft > 0) {
                disasterDurationLeft--; 
              } else {
                activeEvent = DisasterEvent.none; // Kembali jadi sepoi-sepoi 
              }

            } else {
              // LEVEL 20 - 50: BENCANA SERING & DURASINYA LAMA (BRUTAL)
              
              if (disasterDurationLeft > 0) {
                disasterDurationLeft--; // Tahan bencana yang sedang berlangsung
              } else {
                if (tickCount % 4 == 0) { // Cek event baru setiap 4 detik
                  if (rng.nextDouble() < 0.70) { // 70% peluang badai (sangat sering)
                    disasterDurationLeft = rng.nextInt(4) + 5; // Durasi bencana 5 - 8 detik (Lama!)
                    _triggerRandomDisaster();
                  } else {
                    activeEvent = DisasterEvent.none; // Jeda sepoi-sepoi sesaat
                  }
                }
              }
            }

            // === PENERAPAN GAYA ANGIN ===
            if (activeEvent == DisasterEvent.tornado) {
              tornadoToggle = -tornadoToggle;
              currentWind = tornadoToggle * (maxWindIntensity + 10); 
            } 
            else if (activeEvent == DisasterEvent.eruption) {
              currentWind = eventDirectionLock * (maxWindIntensity + 15);
            } 
            else if (activeEvent == DisasterEvent.thunderstorm) {
              int randomForce = rng.nextInt(maxWindIntensity) + 15;
              int randomDirection = rng.nextBool() ? 1 : -1;
              currentWind = randomDirection * randomForce;
            } 
            else {
              // Angin sepoi-sepoi (lebih ringan kekuatannya agar kerasa bedanya dari bencana besar)
              int direction = rng.nextBool() ? 1 : -1;
              if (rng.nextDouble() < 0.40 && currentWind != 0) {
                direction = currentWind.sign.toInt(); 
              }
              currentWind = direction * (rng.nextInt(maxWindIntensity ~/ 2 + 1) + 3); 
            }
          }

          _calculateBalance();
          
          double currentRatio = (currentBalance / maxTolerance).abs();

          if (currentRatio > 1.0) {
            _gameOver(reason: "Gubrak! Tumbang Dihantam Badai Ekstrem! 💥");
          } 
          else if (timeLeft <= 0) {
            if (currentRatio <= 0.40) { 
              _winLevel();
            } else {
              _gameOver(reason: "Waktu Habis! Leher Capy Masih Oleng Di Luar Zona Hijau! 🥶");
            }
          }
        });
      });
    });
  }

  // Fungsi helper memanggil bencana secara acak
  void _triggerRandomDisaster() {
    int eventType = rng.nextInt(3);
    if (eventType == 0) {
      activeEvent = DisasterEvent.tornado;
      HapticFeedback.mediumImpact();
      _playSound('tornado.mp3');
    } else if (eventType == 1) {
      activeEvent = DisasterEvent.eruption;
      eventDirectionLock = rng.nextBool() ? 1 : -1; 
      HapticFeedback.heavyImpact();
      _playSound('eruption.mp3');
    } else {
      activeEvent = DisasterEvent.thunderstorm;
      HapticFeedback.mediumImpact();
      _playSound('thunder.mp3');
    }
  }

  void _calculateBalance() {
    double totalTorque = 0;
    double centerCol = (cols - 1) / 2.0; 

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (grid[r][c].type != ItemType.empty) {
          int weight = grid[r][c].weight;
          double colDistance = c - centerCol; 
          int heightArm = rows - r;   
          
          totalTorque += weight * colDistance * heightArm;
        }
      }
    }
    currentBalance = totalTorque.round() + currentWind;
  }

  void _handleSwipe(int r, int c, DragUpdateDetails details) {
    if (!isPlaying || grid[r][c].type == ItemType.empty || _isSwiping) return;

    final dx = details.delta.dx;
    final dy = details.delta.dy;

    if (dx.abs() > 10 || dy.abs() > 10) {
      _isSwiping = true; 
      
      int targetR = r;
      int targetC = c;

      if (dx.abs() > dy.abs()) {
        if (dx > 0) targetC++; 
        else targetC--; 
      } else {
        if (dy > 0) targetR++; 
        else targetR--; 
      }

      if (targetR >= 0 && targetR < rows && targetC >= 0 && targetC < cols) {
        if (grid[targetR][targetC].type == ItemType.empty) {
          HapticFeedback.lightImpact(); 
          _playSound('swipe.mp3'); 
          
          setState(() {
            grid[targetR][targetC] = grid[r][c];
            grid[r][c] = BalanceItem.empty();
            _calculateBalance(); 
            
            if ((currentBalance / maxTolerance).abs() > 1.0) {
              _gameOver(reason: "Ooopps! Salah Geser Beban Malah Bikin Tumbang Instan! 💥");
            }
          });
        }
      }
    }
  }

  void _gameOver({required String reason}) {
    isPlaying = false;
    _gameTimer?.cancel();
    HapticFeedback.vibrate(); 
    _playSound('crash.mp3'); 

    _showDialog("Gagal Stabil! ❌", reason, Colors.redAccent, () => _startProceduralLevel(level), "Tantang Ulang Area $level");
  }
void _winLevel() {
    isPlaying = false;
    _gameTimer?.cancel();
    _playSound('win.mp3'); 
    
    bool isTamat = level == maxLevel;
    
    // KUNCI PERBAIKAN: 
    // Simpan Highscore SECARA REALTIME saat itu juga ketika menang.
    // Jadi kalau user pencet tombol 'back' skornya nggak hilang.
    if (level >= highScore) {
       highScore = level + 1; // Update highscore ke level selanjutnya
       _saveHighScore(highScore); 
    }

    _showDialog(
      "Zen Master! 🧘‍♂️", 
      isTamat ? "Luar Biasa! Level 50 Berhasil Ditaklukkan!" : "Sempurna! Kamu Berhasil Menahan Badai Tepat di Zona Hijau!", 
      Colors.teal, 
      () {
        if (isTamat) {
          _startProceduralLevel(1);
        } else {
          _startProceduralLevel(level + 1);
        }
      }, 
      isTamat ? "Main Lagi dr Level 1" : "Maju ke Area ${level + 1}"
    );
  }

  void _showDialog(String title, String content, Color color, VoidCallback onPressed, String btnText) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: const Color(0xFF1E293B),
        title: Text(title, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
        content: Text(content, style: const TextStyle(color: Colors.white70, fontSize: 16)),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            onPressed: () {
              Navigator.pop(context);
              onPressed();
            },
            child: Text(btnText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  Widget _buildDisasterNotification() {
    String text = "⚠️ STATUS CUACA: ANGIN SEPOI-SEPOI";
    Color bannerColor = Colors.greenAccent;

    if (timeLeft <= 5) {
      text = "🚨 CRUNCH TIME: BADAI TERKUNCI! SEIMBANGKAN POSISI GRAB-AND-GO!!";
      bannerColor = Colors.orangeAccent;
    } else if (activeEvent == DisasterEvent.tornado) {
      text = "🌪️ PERINGATAN: ANGIN PUTING BELIUNG (KIRI-KANAN EXTREME!)";
      bannerColor = Colors.purpleAccent;
    } else if (activeEvent == DisasterEvent.eruption) {
      String side = eventDirectionLock == 1 ? "KANAN" : "KIRI";
      text = "🌋 AWAS: ERUPSI GUNUNG BERAPI (TEKANAN KONSTAN KE $side!)";
      bannerColor = Colors.orangeAccent;
    } else if (activeEvent == DisasterEvent.thunderstorm) {
      text = "⛈️ BAHAYA: BADAI PETIR GELEDEK (GAYA ANGIN ACAK TOTAL!)";
      bannerColor = Colors.redAccent;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bannerColor.withOpacity(0.5), width: 1.5),
      ),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: bannerColor, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double balanceRatio = (currentBalance / maxTolerance).clamp(-1.0, 1.0);
    if (grid.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.amberAccent)),
      );
    }
    Color statusColor;
    if (balanceRatio.abs() <= 0.40) {
      statusColor = const Color(0xFF4ADE80); 
    } else if (balanceRatio.abs() <= 0.75) {
      statusColor = Colors.orangeAccent; 
    } else {
      statusColor = Colors.redAccent; 
    }

    double visualRotation = balanceRatio * 0.10; 

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/balance/bg.png'),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(Colors.black45, BlendMode.darken),
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildPremiumHeader(balanceRatio, statusColor),
              _buildDisasterNotification(),
              
              const Spacer(flex: 1),
              
              Center(
                child: AnimatedRotation(
                  turns: visualRotation,
                  duration: const Duration(milliseconds: 250), 
                  curve: Curves.easeOutCubic, 
                  alignment: const Alignment(0.0, 1.1), 
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 300, 
                        child: GridView.builder(
                          shrinkWrap: true, 
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.0,
                          ),
                          itemCount: rows * cols,
                          itemBuilder: (context, index) {
                            int r = index ~/ cols;
                            int c = index % cols;
                            BalanceItem item = grid[r][c];

                            return GestureDetector(
                              onPanStart: (_) => _isSwiping = false,
                              onPanUpdate: (details) => _handleSwipe(r, c, details),
                              child: _buildGridItem(item),
                            );
                          },
                        ),
                      ),
                      
                      const SizedBox(height: 10),
                      
                      SizedBox(
                        width: 300,
                        height: 150, 
                        child: Image.asset(
                          'assets/images/balance/capy.png',
                          fit: BoxFit.contain, 
                          alignment: Alignment.topCenter,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              
              const Spacer(flex: 2), 
              
              Container(
                margin: const EdgeInsets.only(bottom: 24, left: 24, right: 24),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withOpacity(0.15)),
                ),
                child: const Text(
                  "🔥 HARDCORE DISASTER MODE 🔥\nSetir kestabilan leher Capy melawan badai! Wajib mendarat di zona HIJAU saat waktu habis untuk lolos!",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.amberAccent, fontWeight: FontWeight.bold, height: 1.4, letterSpacing: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPremiumHeader(double balanceRatio, Color statusColor) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.2)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text("AREA ", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 1)),
                        Text("$level / $maxLevel", style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w900, fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text("$timeLeft s", style: TextStyle(color: timeLeft <= 5 ? Colors.orangeAccent : Colors.white, fontWeight: FontWeight.w900, fontSize: 26)),
                  ],
                ),
                _buildWindIndicatorPremium(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        const Text("BEST AREA ", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 1)),
                        Text("$highScore", style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.w900, fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 90,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.black45, 
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white24)
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 45 + (balanceRatio * 45) - 8,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: 16, 
                              height: 16, 
                              decoration: BoxDecoration(
                                color: statusColor, 
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                                boxShadow: [BoxShadow(color: statusColor.withOpacity(0.6), blurRadius: 6)]
                              )
                            ),
                          )
                        ],
                      ),
                    )
                  ],
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWindIndicatorPremium() {
    String direction = currentWind < 0 ? "⏪ BLAST" : currentWind > 0 ? "BLAST ⏩" : "-";
    Color windColor = currentWind == 0 ? Colors.white70 : Colors.cyanAccent;
    
    return Column(
      children: [
        const Text("STORM SPEED", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 1)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: windColor.withOpacity(0.4)),
          ),
          child: Text(
            (timeLeft <= 5) ? "🔒 FROZEN" : "$direction ${currentWind.abs() > 0 ? currentWind.abs() : 'Calm'}",
            style: TextStyle(color: (timeLeft <= 5) ? Colors.orangeAccent : windColor, fontWeight: FontWeight.w900, fontSize: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildGridItem(BalanceItem item) {
    if (item.type == ItemType.empty) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.08), width: 1.5),
        ),
      );
    }
    
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12), 
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Image.asset(
          item.imagePath,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}