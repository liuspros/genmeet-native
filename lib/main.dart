import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'logos.dart';
import 'push.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Brightness.light));
  final prefs = await SharedPreferences.getInstance();
  runApp(GenMeetApp(state: AppState(prefs)));
}

class GenMeetApp extends StatelessWidget {
  const GenMeetApp({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: MaterialApp(
          title: 'GenMeet',
          debugShowCheckedModeBanner: false,
          navigatorKey: navKey,
          theme: buildTheme(),
          home: const Root(),
        ),
      );
}

// Blue splash for a few seconds, then either sign-in or the app.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool splash = true;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2800), () { if (mounted) setState(() => splash = false); });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (splash || !s.ready) return const SplashScreen();
    if (s.user != null && s.profile != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Push.start());
      return const Shell();
    }
    return const LoginScreen();
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.blue,
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          appMark(120),
          const SizedBox(height: 18),
          const Text('GenMeet', style: TextStyle(fontSize: 36, fontWeight: FontWeight.w500, letterSpacing: -1)),
          const SizedBox(height: 6),
          const Text('Your class, one tap away.', style: TextStyle(fontSize: 15, color: Color(0xFFDCE5FF))),
        ])),
      );
}
