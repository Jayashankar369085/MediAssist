import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'constants/theme.dart';
import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';
import 'services/theme_service.dart';
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // Initialise the plugin without prompting here; notification and exact-alarm
  // permissions are requested when the user opens the reminder screen.
  try {
    await NotificationService.instance.init(requestPermissions: false);
  } catch (error) {
    debugPrint('Notification initialisation failed: $error');
  }

  runApp(const MediAssistApp());
  
}

class MediAssistApp extends StatelessWidget {
  const MediAssistApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.instance.mode,
      builder: (context, themeMode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'MediAssist',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: const SplashScreen(),
        );
      },
    );
  }
}
