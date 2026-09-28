import 'package:flutter/material.dart';
import 'services/tag_storage_service.dart';
import 'ui/screens/home_screen.dart';
import 'ui/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TagStorageService.init();

  runApp(const RfidClonerApp());
}

class RfidClonerApp extends StatelessWidget {
  const RfidClonerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RFID & NFC Cloner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: const HomeScreen(),
    );
  }
}
