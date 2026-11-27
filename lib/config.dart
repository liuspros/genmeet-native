// Your deployed web app. The same server API powers the web app and this app.
const apiBase = 'https://thegenmeet.vercel.app';

// Student IDs are stored upper-case with "/" turned into "-".
String normId(String s) => s.trim().toUpperCase().replaceAll('/', '-');

// ID + password sign-in uses a private address derived from the ID (same rule as the web app).
String idEmail(String id) => 'id-${normId(id).replaceAll(RegExp(r'[^A-Z0-9]+'), '-')}@genmeet.invalid';

// Must match the package name used when the Android project was created.
const androidPackage = 'com.genmeet.genmeet_app';
