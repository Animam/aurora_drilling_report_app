import 'package:aurora_drilling_report/app/kiosk_controller.dart';
import 'package:aurora_drilling_report/features/auth/presentation/login_screen.dart';
import 'package:flutter/material.dart';


class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aurora Drilling App Mobile',
      debugShowCheckedModeBanner: true,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      // KioskController reste monte quelle que soit la navigation : il
      // verrouille la tablette et la re-verrouille au retour au premier plan.
      builder: (context, child) =>
          KioskController(child: child ?? const SizedBox.shrink()),
      home: const LoginScreen(),
    );
  }
}
