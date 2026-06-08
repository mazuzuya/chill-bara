import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:ui';
import 'package:audioplayers/audioplayers.dart';

// ==========================================
// AUDIO MANAGER (SINGLETON)
// ==========================================
class AudioManager {
  static final AudioManager _instance = AudioManager._internal();
  factory AudioManager() => _instance;
  AudioManager._internal();

  final AudioPlayer _bgmPlayer = AudioPlayer();
  bool _isAudioOn = true;
  bool _isPlaying = false;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _isAudioOn = prefs.getBool('audio_enabled') ?? true;
    _bgmPlayer.setReleaseMode(ReleaseMode.loop); 
  }

  bool get isAudioOn => _isAudioOn;

  Future<void> playDashboardBgm() async {
    if (_isAudioOn && !_isPlaying) {
      await _bgmPlayer.play(AssetSource('audio/bgm.mp3'));
      _isPlaying = true;
    }
  }

  Future<void> pauseBgm() async {
    if (_isPlaying) {
      await _bgmPlayer.pause();
      _isPlaying = false;
    }
  }

  Future<void> toggleAudio(bool isOn) async {
    _isAudioOn = isOn;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('audio_enabled', isOn);

    if (_isAudioOn) {
      playDashboardBgm();
    } else {
      await _bgmPlayer.pause();
      _isPlaying = false;
    }
  }
}

// ==========================================
// SETTINGS SCREEN
// ==========================================
class CapySettingsScreen extends StatefulWidget {
  const CapySettingsScreen({super.key});

  @override
  State<CapySettingsScreen> createState() => _CapySettingsScreenState();
}

class _CapySettingsScreenState extends State<CapySettingsScreen> {
  bool _isAudioOn = AudioManager().isAudioOn;
  
  // Progress Level Game (Default 1)
  int _levelPipeline = 1;
  int _levelBalance = 1;
  int _levelConductor = 1;
  int _levelStealth = 1;

  final int _maxLevelGlobal = 50;

  @override
  void initState() {
    super.initState();
    _loadProgressData();
  }

  // Tambahkan fungsi untuk me-refresh data saat layar aktif kembali
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Memaksa refresh data setiap kali ada perubahan dependensi (saat pop kembali ke layar ini)
    _loadProgressData();
  }

  // --- AMBIL DATA DARI LOCAL STORAGE (SINKRONISASI) ---
  Future<void> _loadProgressData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      // PERHATIAN: Pastikan 'key' di bawah ini SAMA PERSIS dengan 
      // yang kamu tulis di fungsi _saveHighScore() di masing-masing mini-game.
      _levelPipeline = prefs.getInt('level_pipeline') ?? 1;
      _levelBalance = prefs.getInt('level_balance') ?? 1;
      _levelConductor = prefs.getInt('level_conductor') ?? 1;
      _levelStealth = prefs.getInt('stealth_unlocked_level') ?? 1;
      
      _isAudioOn = prefs.getBool('audio_enabled') ?? true;
    });
  }

  void _toggleAudio(bool value) {
    setState(() {
      _isAudioOn = value;
    });
    AudioManager().toggleAudio(value); 
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/pipe/bg.png'), 
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: _buildSettingsPanel(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.5),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withOpacity(0.5), width: 2),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            ),
          ),
          const Expanded(
            child: Text(
              "SISTEM PENGATURAN",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                shadows: [Shadow(color: Colors.black, blurRadius: 10)],
              ),
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _buildSettingsPanel() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF37474F), width: 3),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 20, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF1E293B).withOpacity(0.85),
                  const Color(0xFF0F172A).withOpacity(0.95),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: const [
                    Icon(Icons.tune_rounded, color: Colors.white, size: 24),
                    SizedBox(width: 10),
                    Text(
                      "PREFERENSI AUDIO",
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildAudioToggle(),
                
                const SizedBox(height: 24),
                Divider(color: Colors.white.withOpacity(0.1), thickness: 2),
                const SizedBox(height: 24),

                Row(
                  children: const [
                    Icon(Icons.military_tech_rounded, color: Colors.white, size: 24),
                    SizedBox(width: 10),
                    Text(
                      "REKAM JEJAK CAPYBARA",
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                
                // MENGGAMBAR PROGRESS BERDASARKAN LOCAL STORAGE
                _buildProgressItem(
                  title: "Capy Onsen", subtitle: "Pipeline Panas", icon: "♨️", level: _levelPipeline, maxLevel: _maxLevelGlobal,
                ),
                _buildProgressItem(
                  title: "Capy Balance", subtitle: "Menara Keseimbangan", icon: "🪵", level: _levelBalance, maxLevel: _maxLevelGlobal,
                ),
                _buildProgressItem(
                  title: "Ansambel Musikal", subtitle: "Capy Conductor", icon: "🎵", level: _levelConductor, maxLevel: _maxLevelGlobal,
                ),
                _buildProgressItem(
                  title: "Stealth Capy", subtitle: "Operasi Infiltrasi", icon: "🥷", level: _levelStealth, maxLevel: 50,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                _isAudioOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                color: _isAudioOn ? const Color(0xFF00FFCC) : Colors.grey,
                size: 28,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Suara Latar & Efek", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(
                    _isAudioOn ? "Aktif" : "Mati",
                    style: TextStyle(color: _isAudioOn ? const Color(0xFF00FFCC) : Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          Switch(
            value: _isAudioOn,
            onChanged: _toggleAudio,
            activeColor: const Color(0xFF00FFCC),
            activeTrackColor: const Color(0xFF00FFCC).withOpacity(0.3),
            inactiveThumbColor: Colors.grey,
            inactiveTrackColor: Colors.white.withOpacity(0.1),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressItem({
    required String title, required String subtitle, required String icon, required int level, required int maxLevel,
  }) {
    // Pengaman: Jangan sampai progress > 1.0 atau Error Division by Zero
    double progress = maxLevel > 0 ? (level / maxLevel).clamp(0.0, 1.0) : 0;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          Container(
            height: 45, width: 45,
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(child: Text(icon, style: const TextStyle(fontSize: 24))),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                    Text("Lv $level / $maxLevel", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 10)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.black.withOpacity(0.5),
                    color: const Color(0xFFFF6B00),
                    minHeight: 6,
                  ),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}