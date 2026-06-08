import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart'; 
import 'dart:async';
import 'dart:math';

// ==========================================
// MODEL DATA & ALGORITMA GRAPH
// ==========================================
enum PipeType { straight, corner, tShape, cross, empty }

class PipeNode {
  final PipeType type;
  int rotation; 
  bool isFilled; 
  bool isLocked; 

  PipeNode({required this.type, this.rotation = 0, this.isFilled = false, this.isLocked = false});

  List<bool> get connections {
    if (type == PipeType.empty) return [false, false, false, false];

    List<bool> baseConfig;
    switch (type) {
      case PipeType.straight: baseConfig = [true, false, true, false]; break;
      case PipeType.corner:   baseConfig = [true, true, false, false]; break;
      case PipeType.tShape:   baseConfig = [true, true, false, true]; break;
      case PipeType.cross:    baseConfig = [true, true, true, true]; break;
      default:                baseConfig = [false, false, false, false];
    }

    List<bool> rotatedConfig = List.filled(4, false);
    for (int i = 0; i < 4; i++) {
      rotatedConfig[(i + rotation) % 4] = baseConfig[i];
    }
    return rotatedConfig;
  }
}

class PipelineLevel {
  final int level;
  final int cols;
  final int rows;
  final int startRow; 
  final int endRow;   
  final List<List<PipeNode>> gridConfig;

  PipelineLevel(this.level, this.cols, this.rows, this.startRow, this.endRow, this.gridConfig);
}

// ==========================================
// MAIN GAME STATE
// ==========================================
class YuzuPipelineScreen extends StatefulWidget {
  const YuzuPipelineScreen({super.key});

  @override
  State<YuzuPipelineScreen> createState() => _YuzuPipelineScreenState();
}

class _YuzuPipelineScreenState extends State<YuzuPipelineScreen> {
  // FIX: Ubah dari 'late' menjadi nullable agar aman saat proses async memuat data
  PipelineLevel? currentLevel;
  int level = 1;
  final int maxLevel = 50; 
  int highScore = 1;

  int moves = 0;
  bool isLevelComplete = false;
  final Random rng = Random();

  // === AUDIO STATE ===
  bool _isAudioOn = true;
  final AudioPlayer _bgmPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _initAudioContext();
    _loadGameData();
  }

  @override
  void dispose() {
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
    final savedLevel = prefs.getInt('level_pipeline') ?? 1;

    setState(() {
      level = savedLevel;
      highScore = savedLevel;
      _isAudioOn = prefs.getBool('audio_enabled') ?? true;
    });

    _startLevel(level);

    if (_isAudioOn) {
      _bgmPlayer.setReleaseMode(ReleaseMode.loop);
      _bgmPlayer.play(AssetSource('audio/yuzupipe/bgm.mp3'));
    }
  }

  Future<void> _saveHighScore(int level) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('level_pipeline', level);
  }

  Future<void> _playSound(String fileName) async {
    if (_isAudioOn) {
      final sfxPlayer = AudioPlayer();
      await sfxPlayer.play(AssetSource('audio/yuzupipe/$fileName'));
      sfxPlayer.onPlayerComplete.listen((_) {
        sfxPlayer.dispose();
      });
    }
  }

  void _startLevel(int targetLevel) {
    setState(() {
      level = targetLevel;
      moves = 0;
      isLevelComplete = false;

      if (level > highScore) {
        highScore = level;
        _saveHighScore(highScore);
      }
      currentLevel = _generateProceduralLevel(level);
      _evaluateFlow(isInitialCheck: true); 
    });
  }

  PipelineLevel _generateProceduralLevel(int lvl) {
    int c = 4 + (lvl ~/ 8);  
    int r = 4 + (lvl ~/ 6);  
    c = min(c, 8); 
    r = min(r, 10);

    int sRow = rng.nextInt(r);
    int eRow = rng.nextInt(r);

    List<List<PipeType>> layout = List.generate(r, (_) => List.filled(c, PipeType.empty));

    int currR = sRow;
    int currC = 0;
    List<Point<int>> path = [Point(currR, currC)];

    while (currC < c - 1) {
      if (rng.nextBool()) {
        int targetR = rng.nextInt(r);
        int step = targetR > currR ? 1 : -1;
        while (currR != targetR) {
          currR += step;
          path.add(Point(currR, currC));
        }
      }
      currC++;
      path.add(Point(currR, currC));
    }
    
    int step = eRow > currR ? 1 : -1;
    while (currR != eRow) {
      currR += step;
      path.add(Point(currR, currC));
    }

    for (int i = 0; i < path.length; i++) {
      Point<int> prev = i > 0 ? path[i-1] : Point(path[i].x, path[i].y - 1);
      Point<int> curr = path[i];
      Point<int> next = i < path.length - 1 ? path[i+1] : Point(path[i].x, path[i].y + 1);

      bool hasTop = (prev.x == curr.x - 1) || (next.x == curr.x - 1);
      bool hasBottom = (prev.x == curr.x + 1) || (next.x == curr.x + 1);
      bool hasLeft = (prev.y == curr.y - 1) || (next.y == curr.y - 1);
      bool hasRight = (prev.y == curr.y + 1) || (next.y == curr.y + 1);

      PipeType type;
      if ((hasLeft && hasRight) || (hasTop && hasBottom)) {
         type = PipeType.straight;
      } else {
         type = PipeType.corner;
      }

      if (lvl > 5 && rng.nextDouble() < (0.1 + (lvl * 0.01))) {
          type = rng.nextBool() ? PipeType.tShape : PipeType.cross;
      }

      layout[curr.x][curr.y] = type;
    }

    for (int row = 0; row < r; row++) {
      for (int col = 0; col < c; col++) {
        if (layout[row][col] == PipeType.empty) {
          int rand = rng.nextInt(4);
          layout[row][col] = PipeType.values[rand];
        }
      }
    }

    List<List<PipeNode>> gridConfig = List.generate(r, (row) => List.generate(c, (col) {
       bool isLocked = lvl >= 10 && rng.nextDouble() < 0.05 && layout[row][col] == PipeType.straight; 
       return PipeNode(
         type: layout[row][col],
         rotation: rng.nextInt(4), 
         isLocked: isLocked
       );
    }));

    return PipelineLevel(level, c, r, sRow, eRow, gridConfig);
  }

  void _evaluateFlow({bool isInitialCheck = false}) {
    // Balut ke variabel lokal untuk menghindari pengecekan null berulang
    final levelData = currentLevel;
    if (levelData == null) return;

    int rows = levelData.rows;
    int cols = levelData.cols;
    
    int oldFilledCount = 0;
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (levelData.gridConfig[r][c].isFilled) {
          oldFilledCount++;
        }
        levelData.gridConfig[r][c].isFilled = false;
      }
    }

    PipeNode startNode = levelData.gridConfig[levelData.startRow][0];
    if (!startNode.connections[3]) return; 

    List<List<bool>> visited = List.generate(rows, (_) => List.filled(cols, false));
    bool reachedEnd = false;

    void dfs(int r, int c) {
      if (r < 0 || r >= rows || c < 0 || c >= cols) return;
      if (visited[r][c]) return;

      PipeNode current = levelData.gridConfig[r][c];
      List<bool> conn = current.connections;
      
      visited[r][c] = true;
      current.isFilled = true; 

      if (r == levelData.endRow && c == cols - 1 && conn[1]) { 
        reachedEnd = true;
      }

      if (conn[0] && r > 0 && levelData.gridConfig[r - 1][c].connections[2]) dfs(r - 1, c);
      if (conn[1] && c < cols - 1 && levelData.gridConfig[r][c + 1].connections[3]) dfs(r, c + 1);
      if (conn[2] && r < rows - 1 && levelData.gridConfig[r + 1][c].connections[0]) dfs(r + 1, c);
      if (conn[3] && c > 0 && levelData.gridConfig[r][c - 1].connections[1]) dfs(r, c - 1);
    }

    dfs(levelData.startRow, 0);

    int newFilledCount = 0;
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (levelData.gridConfig[r][c].isFilled) {
          newFilledCount++;
        }
      }
    }

    if (reachedEnd && !isLevelComplete) {
      isLevelComplete = true;
      HapticFeedback.heavyImpact();
      _playSound('win.mp3'); 
      Future.delayed(const Duration(milliseconds: 600), _showWinDialog);
    } else if (!isInitialCheck && newFilledCount > oldFilledCount) {
      _playSound('flow.mp3'); 
    }
  }

  void _handlePipeTap(int r, int c) {
    if (isLevelComplete) return;
    
    final levelData = currentLevel;
    if (levelData == null) return;
    
    PipeNode node = levelData.gridConfig[r][c];
    if (node.type == PipeType.empty || node.isLocked) {
      if (node.isLocked) {
        HapticFeedback.vibrate(); 
        _playSound('locked.mp3'); 
      }
      return; 
    }

    setState(() {
      node.rotation = (node.rotation + 1) % 4; 
      moves++;
    });
    
    HapticFeedback.selectionClick();
    _playSound('click.mp3'); 
    _evaluateFlow(); 
  }

  void _showWinDialog() {
    bool isTamat = level == maxLevel;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C3E50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Colors.amberAccent)),
        title: const Text("Capy Senang! 🛁", style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold)),
        content: Text(
          isTamat ? "Wow, otakmu selevel insinyur ledeng! Semua Capy sudah berendam." : "Air hangat mengalir sempurna! (Total Putaran: $moves)",
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade700),
            onPressed: () async {
              Navigator.pop(context);
              if (!isTamat) {
                await _saveHighScore(level + 1);
                _startLevel(level + 1);
              } else {
                await _saveHighScore(maxLevel);
                _startLevel(1);
              }
            },
            child: Text(isTamat ? "Main dari Awal" : "Area Berikutnya", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // FIX LOADING GUARD: Jika level belum digenerate (masih null), tampilkan loading spinner
    final levelData = currentLevel;
    if (levelData == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF1E293B),
        body: Center(
          child: CircularProgressIndicator(color: Colors.amberAccent),
        ),
      );
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/pipe/bg.png'),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(Colors.black45, BlendMode.darken),
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // BANNER ATAS (tittle.png)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                width: double.infinity,
                height: 90,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Image.asset(
                      'assets/images/pipe/tittle.png',
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.fill,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text("PIPELINE", style: TextStyle(color: Colors.amberAccent, fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w800)),
                              Text("Area $level", style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                            ],
                          ),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text("MOVES", style: TextStyle(color: Colors.white60, fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w800)),
                              Text("$moves", style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                            ],
                          )
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // GAME BOARD
              Expanded(
                flex: 4, 
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      int cols = levelData.cols;
                      int rows = levelData.rows;

                      double availableWidth = constraints.maxWidth - 115; 
                      double availableHeight = constraints.maxHeight - 20; 
                      
                      double tileSize = min(availableWidth / cols, availableHeight / rows).floorToDouble();
                      
                      double gridWidth = tileSize * cols;
                      double gridHeight = tileSize * rows;

                      return Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // KIRI: ICON START 
                          SizedBox(
                            width: 45,
                            height: gridHeight, 
                            child: Column(
                              children: List.generate(rows, (index) {
                                bool isSource = index == levelData.startRow;
                                return SizedBox(
                                  height: tileSize, 
                                  child: Center(
                                    child: isSource 
                                        ? Image.asset(
                                            'assets/images/pipe/start.png',
                                            width: 40,
                                            height: 40,
                                            fit: BoxFit.contain,
                                          )
                                        : null,
                                  ),
                                );
                              }),
                            ),
                          ),
                          
                          // TENGAH: GRID PIPA IMAGE
                          Container(
                            width: gridWidth + 16 + 4, 
                            height: gridHeight + 16 + 4, 
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.4),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.amber.withOpacity(0.2), width: 2), 
                              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 15, offset: Offset(0, 8))],
                            ),
                            child: Column(
                              children: List.generate(rows, (r) {
                                return Row(
                                  children: List.generate(cols, (c) {
                                    PipeNode node = levelData.gridConfig[r][c];
                                    return SizedBox(
                                      width: tileSize,
                                      height: tileSize,
                                      child: Padding(
                                        padding: const EdgeInsets.all(1.0), 
                                        child: GestureDetector(
                                          onTap: () => _handlePipeTap(r, c),
                                          child: PipeWidget(node: node),
                                        ),
                                      ),
                                    );
                                  }),
                                );
                              }),
                            ),
                          ),

                          // KANAN: ICON END
                          SizedBox(
                            width: 50,
                            height: gridHeight,
                            child: Column(
                              children: List.generate(rows, (index) {
                                bool isTarget = index == levelData.endRow;
                                return SizedBox(
                                  height: tileSize, 
                                  child: Center(
                                    child: isTarget 
                                        ? AnimatedScale(
                                            scale: isLevelComplete ? 1.25 : 1.0,
                                            duration: const Duration(milliseconds: 400),
                                            curve: Curves.elasticOut,
                                            child: Image.asset(
                                              'assets/images/pipe/end.png',
                                              width: 45,
                                              height: 45,
                                              fit: BoxFit.contain,
                                            ),
                                          )
                                        : null,
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const Spacer(),
              // FOOTER BANNER
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                width: double.infinity,
                height: 100,
                child: Image.asset(
                  'assets/images/pipe/bottom_tittle.png',
                  fit: BoxFit.contain,
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}

// PipeWidget tetap sama seperti kodemu sebelumnya...

// ==========================================
// WIDGET PIPA PREMIUM (IMAGE ASSET LOADER)
// ==========================================
class PipeWidget extends StatelessWidget {
  final PipeNode node;
  
  const PipeWidget({super.key, required this.node});

  String _getPipeImage(PipeType type) {
    switch (type) {
      case PipeType.straight: return 'assets/images/pipe/1.png';
      case PipeType.corner:   return 'assets/images/pipe/2.png';
      case PipeType.cross:    return 'assets/images/pipe/3.png';
      case PipeType.tShape:   return 'assets/images/pipe/4.png';
      default: return '';
    }
  }

  double _getBaseRotation(PipeType type) {
    switch (type) {
      case PipeType.straight: return pi / 2;  
      case PipeType.corner:   return -pi / 2; 
      case PipeType.tShape:   return -pi / 2; 
      case PipeType.cross:    return 0;       
      default: return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (node.type == PipeType.empty) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.02),
          borderRadius: BorderRadius.circular(8),
        ),
      );
    }

    Widget pipeImage = Image.asset(
      _getPipeImage(node.type),
      fit: BoxFit.contain,
    );

    if (node.isFilled) {
      pipeImage = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.amberAccent.withOpacity(0.35), 
          BlendMode.srcATop,
        ),
        child: pipeImage,
      );
    }

    return AnimatedRotation(
      turns: node.rotation * 0.25, 
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack, 
      child: Transform.rotate(
        angle: _getBaseRotation(node.type),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: node.isFilled ? [
              BoxShadow(
                color: Colors.amberAccent.withOpacity(0.4), 
                blurRadius: 12, 
                spreadRadius: 1
              )
            ] : [],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              pipeImage,
              if (node.isLocked)
                Positioned(
                  bottom: 4, right: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock, size: 14, color: Colors.redAccent),
                  ),
                )
            ],
          ),
        ),
      ),
    );
  }
}