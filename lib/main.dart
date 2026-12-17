import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';

void main() {
  runApp(const MyCarApp());
}

class MyCarApp extends StatelessWidget {
  const MyCarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Car',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xfff4f6fa),
        colorScheme: const ColorScheme.light(
          primary: Color(0xff175cd3),
          onPrimary: Colors.white,
          surface: Color(0xffffffff),
          onSurface: Color(0xff0f1b2d),
          error: Color(0xffd92d20),
        ),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Color(0xff0f1b2d)),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
