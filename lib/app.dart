import 'package:material_ui/material_ui.dart';

import 'features/home/home_screen.dart';
import 'theme.dart';

final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class MomentsApp extends StatelessWidget {
  const MomentsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'moments',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: rootMessengerKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const HomeScreen(),
    );
  }
}

/// Shows a short message from anywhere (e.g. after popping routes).
void showAppMessage(String text) {
  rootMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
