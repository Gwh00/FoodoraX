import 'package:flutter/material.dart';
import 'login_screen.dart';


void main() {
  runApp(const FoodoraXApp());
}

class FoodoraXApp extends StatelessWidget {
  const FoodoraXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FoodoraX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange),
        scaffoldBackgroundColor: const Color(0xFFF9F9F6),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}