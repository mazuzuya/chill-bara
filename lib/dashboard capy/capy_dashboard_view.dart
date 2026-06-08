import 'package:chillbara/capy%20balance/balance_capy_view.dart';
import 'package:chillbara/capy%20conductor/capy_conductor_view.dart';
import 'package:chillbara/capy%20onsen/capy_onsen_view.dart';
import 'package:chillbara/setting/capy_setting.dart';
import 'package:chillbara/stealth/stealth_bara_view.dart';
import 'package:chillbara/yuzu%20pipeline/capy_pipeline_view.dart';
import 'package:flutter/material.dart';
// import 'package:chillbara/setting/capy_setting.dart';
// import 'audio_manager.dart'; // Jangan lupa import AudioManager-nya

class CapyDashboardScreen extends StatefulWidget {
  const CapyDashboardScreen({super.key});

  @override
  State<CapyDashboardScreen> createState() => _CapyDashboardScreenState();
}

class _CapyDashboardScreenState extends State<CapyDashboardScreen> {

  @override
  void initState() {
    super.initState();
    // Nyalakan BGM saat Dashboard pertama kali dibuka
    AudioManager().init().then((_) {
      AudioManager().playDashboardBgm();
    });
  }

  // --- Fungsi Navigasi Pintar (Pause & Resume BGM) ---
  void _navigateToMiniGame(Widget miniGameScreen) {
    AudioManager().pauseBgm(); // 1. Pause BGM
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => miniGameScreen),
    ).then((_) {
      // 2. Play BGM lagi saat kembali ke Dashboard (Jika setting audio ON)
      AudioManager().playDashboardBgm();
    });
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
              _buildPremiumHeader(context),
              const Spacer(),
              Wrap(
                spacing: 16,
                runSpacing: 20,
                alignment: WrapAlignment.center,
                children: [
                  _buildGameCard('assets/images/button/1.png', () {
                  
                    _navigateToMiniGame(YuzuPipelineScreen()); 
                  }),
                  _buildGameCard('assets/images/button/2.png', () {
                    _navigateToMiniGame(ZenBalanceScreen());
                  }),
                  _buildGameCard('assets/images/button/3.png', () {
                    _navigateToMiniGame(CapyConductorScreen());
                  }),
                  _buildGameCard('assets/images/button/4.png', () {
                    _navigateToMiniGame(StealthGameScreen());
                  }),
                ],
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPremiumHeader(BuildContext context) {
    const String stoneTexture = 'assets/images/stone.png';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 24.0, 20.0, 16.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                image: DecorationImage(
                  image: const AssetImage(stoneTexture),
                  fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(
                    Colors.black.withOpacity(0.5),
                    BlendMode.darken,
                  ),
                ),
                boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 15, offset: Offset(0, 10))],
                border: Border.all(color: const Color(0xFF37474F), width: 3),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: const [
                      Text(
                        "CHILL BARA",
                        style: TextStyle(
                          color: Color.fromARGB(255, 234, 230, 212),
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                          fontStyle: FontStyle.italic,
                          shadows: [
                            Shadow(color: Colors.black, blurRadius: 5, offset: Offset(2, 4)),
                            Shadow(color: Color.fromARGB(170, 247, 245, 242), blurRadius: 15, offset: Offset(0, 0)),
                          ],
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF6B00), size: 28),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "🔥 PETUALANGAN EPIK Chill-Capy",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      shadows: [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 2))],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Container(
            height: 65, width: 65,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              image: DecorationImage(
                image: const AssetImage(stoneTexture),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.4), BlendMode.darken),
              ),
              border: Border.all(color: const Color(0xFF37474F), width: 3),
              boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 12, offset: Offset(0, 8))],
            ),
            child: IconButton(
              icon: const Icon(Icons.settings_outlined, color: Color.fromARGB(255, 244, 242, 236), size: 30),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const CapySettingsScreen()),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGameCard(String assetPath, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 160, height: 270,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 20, offset: const Offset(0, 10)),
            BoxShadow(color: Colors.white.withOpacity(0.05), blurRadius: 10, spreadRadius: 1),
          ],
          border: Border.all(color: Colors.white.withOpacity(0.2), width: 1.5),
          image: DecorationImage(
            image: AssetImage(assetPath),
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}