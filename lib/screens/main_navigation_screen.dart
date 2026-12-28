import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/reminder_service.dart';
import '../services/theme_service.dart';
import 'home_screen.dart';
import 'appointment_screen.dart';
import 'profile_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() =>
      _MainNavigationScreenState();
}

class _MainNavigationScreenState
    extends State<MainNavigationScreen> {

  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadTheme();
    _restoreReminderSchedules();
  }

  /// Load the theme saved in the user's profile. Errors are ignored so the
  /// app keeps running with the default dark theme.
  Future<void> _loadTheme() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await ThemeService.instance.loadForUser(user.uid);
  }

  /// Restore OS alarms after a restart/reinstall or timezone change. Firestore
  /// keeps the schedule, so only missing notifications need re-scheduling.
  Future<void> _restoreReminderSchedules() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final report = await ReminderService().rescheduleAll(user.uid);
      debugPrint(
        'Reminder restore: rescheduled=${report.rescheduled} '
        'skipped=${report.skipped} expired=${report.expired} '
        'failed=${report.failed}',
      );
    } catch (error) {
      debugPrint('Reminder restore failed: $error');
    }
  }

  final List<Widget> _screens = [
    const HomeScreen(),
    const AppointmentScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_selectedIndex],

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,

        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },

        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: "Home",
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month),
            label: "Appointments",
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: "Profile",
          ),
        ],
      ),
    );
  }
}