import 'package:chillbara/animal%20diplomat/animal_diplomat_view.dart';
import 'package:chillbara/dashboard%20capy/capy_dashboard_view.dart';
import 'package:chillbara/stealth/stealth_bara_view.dart';
import 'package:chillbara/capy%20conductor/capy_conductor_view.dart';
import 'package:chillbara/capy%20balance/balance_capy_view.dart';
import 'package:chillbara/migration%20bara/migration)_bara_view.dart';
import 'package:chillbara/uber%20bara/uber_bara_view.dart';
import 'package:chillbara/yuzu%20pipeline/capy_pipeline_view.dart';
import 'package:flutter/material.dart';
import 'dart:async';

void main() {
  runApp(const ChillBaraApp());
}

class ChillBaraApp extends StatelessWidget {
  const ChillBaraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChillBara: Game Quests',
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFF3E8E0),
        primarySwatch: Colors.brown,
      ),
      home: const CapyDashboardScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
