"""Builds lib/firebase_options.dart from android/app/google-services.json (no FlutterFire CLI needed)."""
import json

PKG = "com.genmeet.genmeet_app"
g = json.load(open("android/app/google-services.json"))
pi = g["project_info"]
clients = [c for c in g["client"] if c["client_info"]["android_client_info"]["package_name"] == PKG]
if not clients:
    raise SystemExit(f"google-services.json has no Android app with package {PKG}")
c = clients[0]
open("lib/firebase_options.dart", "w").write(f"""import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {{
  static FirebaseOptions get currentPlatform => android;

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: '{c["api_key"][0]["current_key"]}',
    appId: '{c["client_info"]["mobilesdk_app_id"]}',
    messagingSenderId: '{pi["project_number"]}',
    projectId: '{pi["project_id"]}',
    storageBucket: '{pi.get("storage_bucket", "")}',
  );
}}
""")
print("wrote lib/firebase_options.dart")
