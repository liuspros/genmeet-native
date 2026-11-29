import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

// One place for the signed-in user, their courses, classes, chats and unread counts.
class AppState extends ChangeNotifier {
  AppState(this.prefs) {
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
  }
  final SharedPreferences prefs;
  User? user;
  Profile? profile;
  bool ready = false;
  Map<String, String> titles = {};
  List<Meeting> meetings = [];
  Map<String, List<Msg>> msgs = {};
  Map<String, int> seen = {};
  int seenCls = 0;
  String? error;
  Map<String, String> myAttendance = {};
  String _attKey = '';
  StreamSubscription? _attSub;
  String _key = '';
  final List<StreamSubscription> _subs = [];
  StreamSubscription? _authSub, _userSub;

  bool get hasGoogle => user?.providerData.any((p) => p.providerId == 'google.com') ?? false;
  int unread(String c) => (msgs[c] ?? []).where((m) => m.uid != user?.uid && m.t > (seen[c] ?? (1 << 60))).length;
  int get totalUnread => (profile?.courses ?? []).fold(0, (a, c) => a + unread(c));
  bool get freshClasses => meetings.any((m) => m.hostUid != user?.uid && m.createdAt > seenCls);

  void markChatSeen(String c) {
    final t = DateTime.now().millisecondsSinceEpoch;
    prefs.setInt('seen-chat:$c', t);
    seen[c] = t;
    notifyListeners();
  }

  void markClassesSeen() {
    seenCls = DateTime.now().millisecondsSinceEpoch;
    prefs.setInt('seen-classes', seenCls);
    notifyListeners();
  }

  int _init(String k) {
    final t = DateTime.now().millisecondsSinceEpoch;
    prefs.setInt(k, t);
    return t;
  }

  void _fail(Object e) {
    error = (e is FirebaseException && e.code == 'permission-denied')
        ? 'Firebase blocked this read. Publish the latest firestore.rules in the Firebase console.'
        : 'Could not load your data. Check your connection.';
    notifyListeners();
  }

  void _onAuth(User? u) {
    user = u;
    _userSub?.cancel();
    if (u == null) {
      profile = null;
      _key = '-';
      _watch();
      ready = true;
      notifyListeners();
      return;
    }
    _userSub = FirebaseFirestore.instance.doc('users/${u.uid}').snapshots().listen((s) {
      profile = s.exists ? Profile.fromDoc(u.uid, s.data()!) : null;
      ready = true;
      _watch();
      _watchAttendance();
      notifyListeners();
    }, onError: (e) {
      _fail(e);
      profile = null;
      ready = true;
      notifyListeners();
    });
  }

  // A student's own attendance results, one status per class.
  void _watchAttendance() {
    final sid = profile?.studentId ?? '';
    if (sid == _attKey) return;
    _attKey = sid;
    _attSub?.cancel();
    myAttendance = {};
    if (sid.isEmpty) return;
    _attSub = FirebaseFirestore.instance.collection('attendanceRows').where('studentId', isEqualTo: sid).snapshots().listen((s) {
      myAttendance = {for (final d in s.docs) (d.data()['meetingId'] ?? '') as String: (d.data()['status'] ?? '') as String};
      notifyListeners();
    }, onError: (_) {});
  }

  void _watch() {
    final codes = profile?.courses ?? <String>[];
    final key = codes.join(',');
    if (key == _key) return;
    _key = key;
    for (final s in _subs) { s.cancel(); }
    _subs.clear();
    msgs = {}; meetings = []; titles = {};
    error = null;
    if (codes.isEmpty) return;
    final db = FirebaseFirestore.instance;
    for (final c in codes) {
      seen[c] = prefs.getInt('seen-chat:$c') ?? _init('seen-chat:$c');
      _subs.add(db.collection('groups/$c/messages').orderBy('t', descending: true).limit(20).snapshots().listen((s) {
        msgs[c] = s.docs.map(Msg.fromDoc).toList();
        notifyListeners();
      }, onError: _fail));
    }
    seenCls = prefs.getInt('seen-classes') ?? _init('seen-classes');
    final first = codes.take(30).toList();
    _subs.add(db.collection('meetings').where('classCode', whereIn: first).snapshots().listen((s) {
      meetings = s.docs.map(Meeting.fromDoc).toList();
      notifyListeners();
    }, onError: _fail));
    _subs.add(db.collection('groups').where(FieldPath.documentId, whereIn: first).snapshots().listen((s) {
      titles = {for (final d in s.docs) d.id: (d.data()['name'] ?? d.id) as String};
      notifyListeners();
    }, onError: _fail));
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userSub?.cancel();
    _attSub?.cancel();
    for (final s in _subs) { s.cancel(); }
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
