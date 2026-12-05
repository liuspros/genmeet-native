import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../api.dart';
import '../glow.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

// Use this phone as the lecturer's camera. The lecturer starts the class on a computer (webcam, screen share, controls)
// and this phone joins the same class as a second camera. Choose "Camera: my phone" on the computer.
class CameraModeScreen extends StatefulWidget {
  const CameraModeScreen({super.key});
  @override
  State<CameraModeScreen> createState() => _CameraModeState();
}

class _CameraModeState extends State<CameraModeScreen> {
  Room? _room;
  bool _busy = false, _live = false, _back = true, _paused = false;
  String _err = '', _title = '';
  EventsListener<RoomEvent>? _ev;

  // The computer is in charge: it can pause, resume, restart or stop this phone camera.
  Future<void> _command(String c) async {
    final lp = _room?.localParticipant;
    if (lp == null) return;
    try {
      if (c == 'pause') { await lp.setCameraEnabled(false); _paused = true; }
      else if (c == 'resume') { await lp.setCameraEnabled(true); _paused = false; }
      else if (c == 'restart') { await lp.setCameraEnabled(false); await Future.delayed(const Duration(milliseconds: 500)); await lp.setCameraEnabled(true); _paused = false; }
      else if (c == 'stop') { _stop(); return; }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _start(String meetingId, String title) async {
    Glow.hold('join');
    setState(() { _busy = true; _err = ''; });
    try {
      await <Permission>[Permission.camera, Permission.bluetoothConnect].request();
      final d = await api('POST', '/api/live/token', body: {'meetingId': meetingId, 'role': 'camera'});
      final hd = d['quality'] == 'hd';
      final room = Room(
        roomOptions: RoomOptions(
          adaptiveStream: false,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(params: hd ? VideoParametersPresets.h720_169 : VideoParametersPresets.h540_169, cameraPosition: CameraPosition.back),
          // Several qualities, so students on weak data can pick a smaller picture of the phone camera too.
          defaultVideoPublishOptions: VideoPublishOptions(simulcast: true, videoEncoding: hd ? const VideoEncoding(maxBitrate: 1700000, maxFramerate: 24) : const VideoEncoding(maxBitrate: 800000, maxFramerate: 24), videoSimulcastLayers: hd ? [VideoParametersPresets.h216_169, VideoParametersPresets.h540_169] : [VideoParametersPresets.h216_169, VideoParametersPresets.h360_169]),
        ),
      );
      _room = room;
      _ev = room.createListener();
      _ev!.on<DataReceivedEvent>((e) {
        if (e.topic != 'cmd') return;
        try { _command('${(jsonDecode(utf8.decode(e.data)) as Map)['c']}'); } catch (_) {}
      });
      // This phone only sends video: it does not need to receive anyone else's.
      await room.connect('${d['url']}', '${d['token']}', connectOptions: const ConnectOptions(autoSubscribe: false));
      await room.localParticipant?.setCameraEnabled(true);
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      WakelockPlus.enable();
      _title = title;
      _live = true;
    } catch (e) { _err = friendly(e); }
    Glow.release('join');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _flip() async {
    final t = _room?.localParticipant?.videoTrackPublications.firstOrNull?.track;
    if (t is LocalVideoTrack) {
      _back = !_back;
      await t.setCameraPosition(_back ? CameraPosition.back : CameraPosition.front);
    }
  }

  void _shutdown() {
    final room = _room, ev = _ev;
    _room = null; _ev = null;
    Future(() async {
      try { await ev?.dispose(); } catch (_) {}
      try { await room?.disconnect(); } catch (_) {}
      try { await room?.dispose(); } catch (_) {}
    });
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    WakelockPlus.disable();
  }

  void _stop() {
    _shutdown();
    if (mounted) setState(() => _live = false);
  }

  @override
  void dispose() {
    _shutdown();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_live) {
      final Object? track = _room?.localParticipant?.videoTrackPublications.firstOrNull?.track;
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          if (track is VideoTrack) VideoTrackRenderer(track, fit: VideoViewFit.cover) else const Center(child: Text('Starting camera…', style: TextStyle(color: Colors.white70))),
          Positioned(top: 14, left: 20, child: Text(_paused ? 'Phone camera paused by your computer · $_title' : 'Phone camera · $_title', style: const TextStyle(color: Colors.white70))),
          Positioned(
            bottom: 18, left: 0, right: 0,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.tonal(onPressed: _flip, child: const Text('Flip camera')),
              const SizedBox(width: 14),
              FilledButton(style: FilledButton.styleFrom(backgroundColor: C.red), onPressed: _stop, child: const Text('Stop camera')),
            ]),
          ),
        ]),
      );
    }
    final s = AppScope.of(context);
    final me = s.user?.uid;
    final now = DateTime.now();
    final mine = s.meetings.where((m) => m.mode == 'live' && m.hostUid == me && !m.cancelled && m.status != 'ended' && m.end.isAfter(now)).toList();
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => Navigator.pop(context), child: const Text('← Back', style: TextStyle(color: Color(0xFF5B5B63)))),
          gap(8), const HeroTitle('Use phone as camera'), gap(8),
          const Text('Start the class on your computer, then pick it here. Prop this phone sideways. Your computer controls the class.', style: TextStyle(color: Color(0xFF5B5B63))),
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_err.isNotEmpty) ...[Notice(_err), gap(12)],
            if (mine.isEmpty) const Text('No live class from you right now. Start one on your computer first, then come back.', style: TextStyle(color: C.mute)),
            for (final m in mine) ...[
              PillButton(_busy ? 'Connecting…' : '${m.classCode} · ${m.title}', bg: C.blue, fg: Colors.white, leading: const Icon(Icons.videocam_rounded, size: 20), onPressed: _busy ? null : () => _start(m.id, m.title)),
              gap(10),
            ],
          ]),
        ),
      ]),
    );
  }
}
