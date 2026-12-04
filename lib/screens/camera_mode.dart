import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../api.dart';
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
  bool _busy = false, _live = false, _back = true;
  String _err = '', _title = '';

  Future<void> _start(String meetingId, String title) async {
    setState(() { _busy = true; _err = ''; });
    try {
      await <Permission>[Permission.camera, Permission.bluetoothConnect].request();
      final d = await api('POST', '/api/live/token', body: {'meetingId': meetingId, 'role': 'camera'});
      final room = Room(
        roomOptions: RoomOptions(
          adaptiveStream: false,
          dynacast: true,
          defaultCameraCaptureOptions: const CameraCaptureOptions(params: VideoParametersPresets.h540_169, cameraPosition: CameraPosition.back),
          defaultVideoPublishOptions: VideoPublishOptions(simulcast: false, videoEncoding: const VideoEncoding(maxBitrate: 800000, maxFramerate: 24)),
        ),
      );
      _room = room;
      await room.connect('${d['url']}', '${d['token']}');
      await room.localParticipant?.setCameraEnabled(true);
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      WakelockPlus.enable();
      _title = title;
      _live = true;
    } catch (e) { _err = friendly(e); }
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
    final room = _room;
    _room = null;
    Future(() async {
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
      final track = _room?.localParticipant?.videoTrackPublications.firstOrNull?.track;
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          if (track is VideoTrack) VideoTrackRenderer(track, fit: VideoViewFit.cover) else const Center(child: Text('Starting camera…', style: TextStyle(color: Colors.white70))),
          Positioned(top: 14, left: 20, child: Text('Phone camera · $_title', style: const TextStyle(color: Colors.white70))),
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
    final now = DateTime.now().millisecondsSinceEpoch;
    final mine = s.meetings.where((m) => m.mode == 'live' && m.hostUid == me && !m.cancelled && m.status != 'ended' && m.end > now).toList();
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
