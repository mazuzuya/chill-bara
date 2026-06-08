import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:async';
import 'dart:math';
import 'dart:ui';

// ==========================================
// MAIN GAME STATE
// ==========================================
class CapyConductorScreen extends StatefulWidget {
  const CapyConductorScreen({super.key});

  @override
  State<CapyConductorScreen> createState() => _CapyConductorScreenState();
}

class _CapyConductorScreenState extends State<CapyConductorScreen> {
  final int gridSize = 16;
  final int maxLevel = 50;

  final List<String> noteNames = [
    'Do',
    'Re',
    'Mi',
    'Fa',
    'Sol',
    'La',
    'Si',
    'Do^',
    'Re^',
    'Mi^',
    'Fa^',
    'Sol^',
    'La^',
    'Si^',
    'Do^^',
    'Re^^',
  ];

  final List<Color> noteColors = [
    Colors.amber,
    Colors.orangeAccent,
    Colors.amberAccent,
    Colors.yellow,
    Colors.orange,
    Colors.orangeAccent,
    Colors.blueAccent,
    Colors.orangeAccent,
    Colors.redAccent,
    Colors.orange,
    Colors.tealAccent,
    Colors.amber,
    Colors.orangeAccent,
    Colors.orange,
    Colors.tealAccent,
    Colors.brown,
  ];

  List<int> sequence = [];
  int playerStep = 0;
  int level = 1;
  int highScore = 1;

  // SISTEM HATI (NYAWA)
  int lives = 3;
  String? temporaryErrorMessage;

  bool isPlayingSequence = false;
  bool isGameOver = false;

  int? activeTileIndex;
  final Random rng = Random();

  // === AUDIO ENGINE ===
  // BGM dihapus total agar fokus ke suara Ansambel
  bool _isAudioOn = true;

  @override
  void initState() {
    super.initState();
    _initAudioContext();
    _loadGameData();
    _startLevel(1);
  }

  // ==========================================
  // LOGIC: AUDIO & LOCAL STORAGE SINKRONISASI
  // ==========================================
  Future<void> _initAudioContext() async {
    await AudioPlayer.global.setAudioContext(
      AudioContext(
        android: AudioContextAndroid(
          isSpeakerphoneOn: true,
          audioMode: AndroidAudioMode.normal,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.none,
        ),
      ),
    );
  }

  Future<void> _loadGameData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      // ✅ UDAH BENER (Sama dengan _saveHighScore dan Settings)
      highScore = prefs.getInt('level_conductor') ?? 1;

      // Load Setting Audio
      _isAudioOn = prefs.getBool('audio_enabled') ?? true;
    });
  }

  Future<void> _saveHighScore(int score) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('level_conductor', score);
      // Hapus print debug jika sudah dipastikan fix
    } catch (e) {
      debugPrint("Gagal menyimpan high score: $e");
    }
  }

  // ==========================================
  // LOGIC: AUDIO PLAYER INTEGRATION (SFX)
  // ==========================================
  void _playSound(int index) async {
    if (_isAudioOn) {
      try {
        int fileNumber = index + 1;
        final sfxPlayer = AudioPlayer();
        await sfxPlayer.play(AssetSource('audio/doremi/$fileNumber.mp3'));
        sfxPlayer.onPlayerComplete.listen((_) => sfxPlayer.dispose());
      } catch (e) {
        debugPrint("Gagal memutar nada: $e");
      }
    }

    if (index < 5) {
      HapticFeedback.heavyImpact();
    } else if (index < 11) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _playEventSound(String fileName) async {
    if (_isAudioOn) {
      try {
        final sfxPlayer = AudioPlayer();
        await sfxPlayer.play(AssetSource('audio/doremi/$fileName'));
        sfxPlayer.onPlayerComplete.listen((_) => sfxPlayer.dispose());
      } catch (e) {
        debugPrint("Gagal memutar $fileName: $e");
      }
    }
  }

  // ==========================================
  // LOGIC: LEVELING SYSTEM
  // ==========================================
  // ✅ KODE PERBAIKAN di CapyConductorScreen
  void _startLevel(int targetLevel) {
    // Pengaman: Jika targetLevel > maxLevel global (50), tamat, jangan start level lagi
    if (targetLevel > maxLevel && targetLevel != 1) return;

    setState(() {
      level = targetLevel;
      playerStep = 0;
      isGameOver = false;
      lives = 3;
      temporaryErrorMessage = null;
      sequence.clear();

      // --- LOGIKA SAVER LAMA DIHAPUS DARI SINI ---
      // Karena save akan dilakukan TEPAT SAAT PEMAIN MENANG, bukan saat level start.

      int noteCount = level + 2;
      for (int i = 0; i < noteCount; i++) {
        sequence.add(rng.nextInt(gridSize));
      }
    });

    Future.delayed(const Duration(milliseconds: 1000), () {
      if (mounted) _playSequence();
    });
  }

  // ==========================================
  // LOGIC: Memainkan Urutan Lagu
  // ==========================================
  Future<void> _playSequence() async {
    if (!mounted) return;
    setState(() {
      isPlayingSequence = true;
    });

    int tempoDuration = max(150, 500 - (level * 8));
    int gapDuration = max(50, 200 - (level * 4));

    for (int index in sequence) {
      if (!mounted) return;

      setState(() {
        activeTileIndex = index;
      });

      _playSound(index);

      await Future.delayed(Duration(milliseconds: tempoDuration));

      if (!mounted) return;
      setState(() {
        activeTileIndex = null;
      });

      await Future.delayed(Duration(milliseconds: gapDuration));
    }

    if (!mounted) return;
    setState(() {
      isPlayingSequence = false;
    });
  }

  // ==========================================
  // KONTROL PEMAIN & SISTEM HATI
  // ==========================================
  void _handleTap(int index) async {
    if (isPlayingSequence || isGameOver) return;

    setState(() {
      activeTileIndex = index;
    });

    _playSound(index);

    if (index == sequence[playerStep]) {
      // ✅ JIKA NADA BENAR
      playerStep++;

      if (playerStep == sequence.length) {
        // === USER BERHASIL MENYELESAIKAN LEVEL INI ===
        setState(() {
          isPlayingSequence = true; // Lock UI saat proses simpan
        });

        // --- ✅ PENGAMAN SAVER LOGIC BARU ---
        // 1. Simpan level yang BARU SAJA DILEWATI (misal Lvl 3)
        // Kita menunggu (await)prefs sampai benar-benar tertulis di disk sebelum UI lanjut.
        await _saveHighScore(level);

        // 2. Update High Score Lokal
        if (level > highScore) {
          setState(() {
            highScore = level; // update HS lokal di game screen
          });
        }

        Future.delayed(const Duration(milliseconds: 400), () {
          if (!mounted) return;
          setState(() => activeTileIndex = null);

          // 3. Tentukan Langkah Selanjutnya
          if (level >= maxLevel) {
            _triggerWinGame(); // Tamat Total (50)
          } else {
            // ✅ Mulai Level Berikutnya (Lvl 3 + 1 = Lvl 4)
            // Progress Level 3 sudah tersimpan diprefs di atas.
            _startLevel(level + 1);
          }
        });
      } else {
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) setState(() => activeTileIndex = null);
        });
      }
    } else {
      // JIKA NADA SALAH
      setState(() {
        lives--;
      });
      HapticFeedback.vibrate();
      _playEventSound('fail.mp3'); // Panggil audio fail

      Future.delayed(const Duration(milliseconds: 150), () {
        if (mounted) setState(() => activeTileIndex = null);
      });

      if (lives <= 0) {
        _triggerGameOver();
      } else {
        _showTemporaryError();
      }
    }
  }

  void _showTemporaryError() {
    setState(() {
      temporaryErrorMessage = "❌ Fals! Sisa $lives Hati.";
    });
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => temporaryErrorMessage = null);
    });
  }

  void _triggerGameOver() async {
    setState(() {
      isGameOver = true;
      isPlayingSequence = true;
      activeTileIndex = null;
    });

    HapticFeedback.vibrate();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Colors.redAccent, width: 2),
        ),
        title: const Text(
          "Game Over! 😵",
          style: TextStyle(
            color: Colors.redAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          "Kamu kehabisan hati di Level $level.\nTenang, kamu bisa coba lagi dari awal level ini!",
          style: const TextStyle(color: Colors.white70, fontSize: 16),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent.shade400,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(context);
              _startLevel(level);
            },
            child: const Text(
              "Ulangi Level Ini",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _triggerWinGame() {
    _playEventSound('win.mp3'); // Panggil audio win saat tamat

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Colors.greenAccent, width: 2),
        ),
        title: const Text(
          "MAESTRO! 🏆",
          style: TextStyle(
            color: Colors.greenAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          "Gila! Kamu berhasil nyelesaiin Level 50!\nAnsambel Capybara resmi mengangkatmu jadi Konduktor Legendaris.",
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.greenAccent.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(context);
              _startLevel(1);
            },
            child: const Text(
              "Main dari Level 1",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/ansamble/bg.png'),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(Colors.black54, BlendMode.darken),
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // BANNER GAMBAR ANSAMBEL
              Container(
                margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.5),
                      blurRadius: 15,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'assets/images/ansamble/capy_ansambel.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),

              // SUB-BANNER PAPAN SKOR MINIMALIS & NYAWA
              Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 12,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.1)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Text(
                          "STAGE ",
                          style: TextStyle(
                            color: Colors.white54,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                            letterSpacing: 1,
                          ),
                        ),
                        Text(
                          "$level / $maxLevel",
                          style: const TextStyle(
                            color: Colors.amber,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),

                    // INDIKATOR HATI (NYAWA TERSISA)
                    Row(
                      children: List.generate(3, (index) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2.0),
                          child: Icon(
                            index < lives
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: Colors.redAccent,
                            size: 16,
                          ),
                        );
                      }),
                    ),

                    Row(
                      children: [
                        const Text(
                          "BEST ",
                          style: TextStyle(
                            color: Colors.white54,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                            letterSpacing: 1,
                          ),
                        ),
                        Text(
                          "$highScore",
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // STATUS INDIKATOR TEKS
              Container(
                height: 24,
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: temporaryErrorMessage != null
                      ? Text(
                          temporaryErrorMessage!,
                          key: const ValueKey(3),
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        )
                      : isPlayingSequence
                      ? const Text(
                          "🎧 Perhatikan Irama Orkestra...",
                          key: ValueKey(1),
                          style: TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        )
                      : const Text(
                          "🎹 Main kan Melodinya!",
                          key: ValueKey(2),
                          style: TextStyle(
                            color: Colors.greenAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                ),
              ),

              const Spacer(),

              // GRID 4x4 IMAGE LAUNCHPAD
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                        ),
                    itemCount: gridSize,
                    itemBuilder: (context, index) {
                      bool isActive = activeTileIndex == index;
                      Color glowColor = noteColors[index];

                      return GestureDetector(
                        onTapDown: (_) => _handleTap(index),
                        child: AnimatedScale(
                          scale: isActive ? 1.12 : 1.0,
                          duration: const Duration(milliseconds: 150),
                          curve: Curves.easeOutBack,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 100),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: isActive
                                  ? [
                                      BoxShadow(
                                        color: glowColor.withOpacity(0.6),
                                        blurRadius: 15,
                                        spreadRadius: 2,
                                      ),
                                      BoxShadow(
                                        color: Colors.white.withOpacity(0.3),
                                        blurRadius: 8,
                                      ),
                                    ]
                                  : [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.4),
                                        blurRadius: 5,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Stack(
                                children: [
                                  Image.asset(
                                    'assets/images/ansamble/${index + 1}.png',
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  ),
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 100),
                                    color: isActive
                                        ? Colors.transparent
                                        : Colors.black.withOpacity(0.18),
                                  ),
                                  if (isActive)
                                    Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.8),
                                          width: 2.5,
                                        ),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              const Spacer(),

              // FOOTER GAMBAR UTAMA BAWAH
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Image.asset(
                  'assets/images/ansamble/tittle_down.png',
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
