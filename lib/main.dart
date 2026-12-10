import 'glow.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'config.dart';
import 'screens/class_alert.dart';
import 'firebase_options.dart';
import 'logos.dart';
import 'push.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A crash while drawing a screen is normally an empty box in release builds. Show the reason.
  ErrorWidget.builder = (d) => Material(color: Colors.black, child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Text('Screen error: ${d.exceptionAsString()}', style: const TextStyle(color: Colors.white)))));
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final prefs = await SharedPreferences.getInstance();
  // If a class alert opened the app, its call screen is shown first, with no splash or sign-in in between.
  final alert = await consumeLaunchAlert();
  runApp(GenMeetApp(state: AppState(prefs), alert: alert));
}

class GenMeetApp extends StatelessWidget {
  const GenMeetApp({super.key, required this.state, this.alert});
  final AppState state;
  final Map<String, dynamic>? alert;
  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: MaterialApp(
          title: 'GenMeet',
          debugShowCheckedModeBanner: false,
          navigatorKey: navKey,
          theme: buildTheme(),
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            // White hero cards sit under the status bar, so its icons are dark. The blue splash and alert use light icons.
            value: const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, statusBarBrightness: Brightness.light, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Brightness.light),
            child: GlowHost(child: child!),
          ),
          home: alert == null
              ? const Root()
              : ClassAlertScreen(
                  title: '${alert!['title'] ?? ''}',
                  course: '${alert!['course'] ?? ''}',
                  link: '${alert!['link'] ?? ''}',
                  meetingId: '${alert!['meetingId'] ?? ''}',
                  mode: '${alert!['mode'] ?? 'meet'}',
                  onExit: () => navKey.currentState?.pushReplacement(MaterialPageRoute(builder: (_) => const Root())),
                ),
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
      if (s.profile!.role == 'superadmin') return const SuperAdminNotice();
      WidgetsBinding.instance.addPostFrameCallback((_) => Push.start());
      return const Shell();
    }
    return const LoginScreen();
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  // The logo sits exactly where the native splash draws it, so the two blend into one splash.
  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Brightness.light),
        child: Scaffold(
          backgroundColor: C.blue,
          body: Stack(children: [
            Center(child: appMark(120)),
            Align(
              alignment: const Alignment(0, .4),
              child: Column(mainAxisSize: MainAxisSize.min, children: const [
                Text('GenMeet', style: TextStyle(fontSize: 36, fontWeight: FontWeight.w500, letterSpacing: -1)),
                SizedBox(height: 6),
                Text('Your class, one tap away.', style: TextStyle(fontSize: 15, color: Color(0xFFDCE5FF))),
              ]),
            ),
          ]),
        ),
      );
}

// Super admins work on the web panel, where pasting lists is easier.
class SuperAdminNotice extends StatelessWidget {
  const SuperAdminNotice({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListView(padding: EdgeInsets.zero, children: [
          const HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Eyebrow('Super admin'), SizedBox(height: 8), HeroTitle('Use the web panel')])),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Lecturers, courses, students and settings are managed on the web admin panel.', style: TextStyle(color: C.mute, fontSize: 15)),
              gap(18),
              PillButton('Open admin panel', bg: C.blue, fg: Colors.white, onPressed: () => launchUrl(Uri.parse('$apiBase/superadmin'), mode: LaunchMode.externalApplication)),
              gap(12),
              PillButton('Sign out', bg: C.card2, fg: Colors.white, onPressed: () => FirebaseAuth.instance.signOut()),
            ]),
          ),
        ]),
      );
}
