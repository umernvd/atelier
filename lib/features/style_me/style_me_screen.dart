import 'package:flutter/material.dart';

class StyleMeScreen extends StatelessWidget {
  const StyleMeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('STYLE ME')),
      body: const Center(
        child: Text(
          'LLM Chat Interface Goes Here',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
