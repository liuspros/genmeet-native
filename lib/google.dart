import 'package:google_sign_in/google_sign_in.dart';

const meetScopes = ['email', 'https://www.googleapis.com/auth/meetings.space.created'];

// Uses the Google account already signed in on the phone, so lecturers are not asked to sign in again.
Future<String?> meetToken() async {
  final g = GoogleSignIn(scopes: meetScopes);
  final acc = await g.signInSilently() ?? await g.signIn();
  if (acc == null) return null;
  await g.requestScopes(meetScopes);
  return (await acc.authentication).accessToken;
}
