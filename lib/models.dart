import 'package:cloud_firestore/cloud_firestore.dart';

class Profile {
  Profile({required this.uid, required this.name, required this.role, this.studentId, this.googleEmail, required this.courses});
  final String uid, name, role;
  final String? studentId, googleEmail;
  final List<String> courses;
  bool get lecturer => role == 'lecturer';
  factory Profile.fromDoc(String uid, Map<String, dynamic> d) {
    final legacy = (d['classCode'] is String && d['classCode'] != '') ? [d['classCode'] as String] : <String>[];
    return Profile(
      uid: uid,
      name: (d['name'] ?? '') as String,
      role: (d['role'] ?? 'student') as String,
      studentId: d['studentId'] as String?,
      googleEmail: d['googleEmail'] as String?,
      courses: d['courses'] is List ? List<String>.from(d['courses'] as List) : legacy,
    );
  }
}

class Meeting {
  Meeting({required this.id, required this.classCode, required this.title, required this.start, required this.end, required this.link, required this.status, this.lecturerName, this.hostUid, required this.createdAt, this.sharedRecordings = const [], this.sharedTranscripts = const [], this.mode = 'meet'});
  final String id, classCode, title, link, status, mode; // mode: 'live' (GenMeet's own room) or 'meet' (old Google Meet link)
  final DateTime start, end;
  final String? lecturerName, hostUid;
  final int createdAt;
  final List<Map<String, dynamic>> sharedRecordings, sharedTranscripts;
  bool get cancelled => status == 'cancelled';
  factory Meeting.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> s) {
    final d = s.data();
    List<Map<String, dynamic>> lst(Object? v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
    final sa = d['sharedArtifacts'] as Map<String, dynamic>?;
    DateTime ms(Object? v) => DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
    return Meeting(
      id: s.id,
      classCode: (d['classCode'] ?? '') as String,
      title: (d['title'] ?? '') as String,
      start: ms(d['start']),
      end: ms(d['end']),
      link: (d['link'] ?? '') as String,
      status: (d['status'] ?? 'scheduled') as String,
      lecturerName: d['lecturerName'] as String?,
      hostUid: d['hostUid'] as String?,
      createdAt: ((d['createdAt'] ?? 0) as num).toInt(),
      sharedRecordings: lst(sa?['recordings']),
      sharedTranscripts: lst(sa?['transcripts']),
      mode: (d['mode'] ?? 'meet') as String,
    );
  }
}

class Msg {
  Msg({required this.id, required this.uid, required this.name, required this.text, required this.t});
  final String id, uid, name, text;
  final int t;
  factory Msg.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> s) {
    final d = s.data();
    return Msg(
      id: s.id,
      uid: (d['uid'] ?? '') as String,
      name: (d['name'] ?? '') as String,
      text: (d['text'] ?? '') as String,
      t: (d['t'] as Timestamp?)?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}
