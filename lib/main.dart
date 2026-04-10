import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'core/theme/theme.dart';
import 'core/router/router.dart';

void main() async {
  // Ensure Flutter is initialized before loading env variables
  WidgetsFlutterBinding.ensureInitialized();

  // Load the environment variables securely
  await dotenv.load(fileName: ".env");

  runApp(const AtelierApp());
}

class AtelierApp extends StatelessWidget {
  const AtelierApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Atelier',
      debugShowCheckedModeBanner: false,
      theme: AppTheme
          .lightTheme, // This applies the Pale Butterscotch & Green globally
      routerConfig: appRouter, // This handles the Onboarding and Bottom Nav
    );
  }
}
