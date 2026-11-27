import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'config.dart';

class ApiError implements Exception {
  ApiError(this.message);
  final String message;
  @override
  String toString() => message;
}

// Calls the GenMeet server (the same one the web app uses) with the signed-in user's token.
Future<Map<String, dynamic>> api(String method, String path, {Object? body}) async {
  final user = FirebaseAuth.instance.currentUser;
  final req = http.Request(method, Uri.parse('$apiBase$path'));
  req.headers['Content-Type'] = 'application/json';
  if (user != null) req.headers['Authorization'] = 'Bearer ${await user.getIdToken(true)}';
  if (body != null) req.body = jsonEncode(body);
  final res = await http.Response.fromStream(await req.send());
  Map<String, dynamic> d = {};
  try { d = jsonDecode(res.body) as Map<String, dynamic>; } catch (_) {}
  if (res.statusCode >= 400) throw ApiError((d['error'] ?? 'Server error (${res.statusCode}).') as String);
  return d;
}

String friendly(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-credential':
      case 'user-not-found':
      case 'wrong-password':
        return 'Wrong ID or password.';
      case 'network-request-failed':
        return 'No internet connection. Check your network and try again.';
      case 'credential-already-in-use':
        return 'This Gmail is already linked to another ID.';
      case 'operation-not-allowed':
        return 'Turn on Email/Password sign-in in Firebase Authentication.';
    }
    return e.message ?? 'Sign-in failed.';
  }
  if (e is http.ClientException) return 'No internet connection. Check your network and try again.';
  return e.toString().replaceFirst('Exception: ', '');
}
