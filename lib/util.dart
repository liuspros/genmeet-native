import 'package:intl/intl.dart';

String hm(DateTime d) => DateFormat.jm().format(d);

// "Today, 9:00 AM to 10:30 AM"
String when(DateTime s, DateTime e, DateTime now) {
  DateTime day(DateTime x) => DateTime(x.year, x.month, x.day);
  final diff = day(s).difference(day(now)).inDays;
  final label = diff == 0 ? 'Today' : diff == 1 ? 'Tomorrow' : DateFormat('EEE, MMM d').format(s);
  return '$label, ${hm(s)} to ${hm(e)}';
}

// "2d 4h", "2h 15m", "23 min", then "4:59" ticking by the second in the last 5 minutes.
String countdown(Duration d) {
  final s = d.inSeconds;
  if (s <= 0) return 'Now';
  if (s < 300) return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  final m = s ~/ 60;
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  if (h < 24) return '${h}h ${m % 60}m';
  return '${h ~/ 24}d ${h % 24}h';
}
