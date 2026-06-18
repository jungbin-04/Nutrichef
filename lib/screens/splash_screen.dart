import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/main');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    return Scaffold(
      backgroundColor: const Color(0xFFF0E8CC),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: screenHeight * 0.35),  
          Center(
            child: Image.asset(
              'assets/icons/nutriload.gif',
              width: 210,
              fit: BoxFit.scaleDown,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'NUTRICHEF',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 29,
              fontWeight: FontWeight.bold,
              color: Color(0xFF3A3020),

            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '뉴트리와 함께하는 맞춤 영양 레시피',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              color: Color(0xFFD4A830),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}