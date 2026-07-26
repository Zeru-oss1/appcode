import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'auth_screens/login/login_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const PayBirrApp());
}

class PayBirrApp extends StatelessWidget {
  const PayBirrApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PayBirr',
      theme: ThemeData(
        primaryColor: const Color(0xFF0052CC),
        fontFamily: 'Roboto',
      ),
      home: const LoginPage(),
    );
  }
}
