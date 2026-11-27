import 'package:intl/intl.dart';

String hm(DateTime d) => DateFormat.jm().format(d);

// "Today, 9:00 AM to 10:30 AM"
String when(DateTime s, DateTime e, DateTime now) {
  DateTime day(DateTime x) => DateTime(x.year, x.month, x.day);
  final diff = day(s).difference(day(now)).inDays;
  final label = diff == 0 ? 'Today' : diff == 1 ? 'Tomorrow' : DateFormat('EEE, MMM d').format(s);
  return '$label, ${hm(s)} to ${hm(e)}';
}

String countdown(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60;
  if (h >= 24) return '${h ~/ 24}d';
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}
