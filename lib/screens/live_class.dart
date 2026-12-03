import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../api.dart';
import '../theme.dart';

// GenMeet's own live class room (LiveKit).
// Lecturer: camera + mic on, can end the class.
// Student: watch and listen only. The server gives students a token that cannot publish, so
// camera and mic are impossible for them, not just hidden.
// The screen is forced to landscape while the class is open.
class LiveClassScreen extends StatefulWidget {
  const LiveClassScreen({super.key, required this.meetingId, required this.title, required this.host, this.onLeave});
  final String meetingId, title;
  final bool host;
  final VoidCallback? onLeave; // used when the class screen was the first screen (opened from the ringing alert)
  @override
  State<LiveClassScreen> createState() => _LiveClassState();
}

class _LiveClassState extends State<LiveClassScreen> {
  Room? _room;
  EventsListener<RoomEvent>? _events;
  String _err = '';
  bool _connecting = true, _reconnecting = false, _mic = true, _cam = true, _ending = false;
  bool? _fitCover; // null = automatic (cover for the camera, contain for shared slides)
  final Map<String, String> _hands = {}; // identity -> name, lecturer sees who raised a hand
  bool _handUp = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _connect();
  }

  Future<void> _connect() async {
    setState(() { _connecting = true; _err = ''; });
    try {
      final d = await api('POST', '/api/live/token', body: {'meetingId': widget.meetingId});
      final room = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
      room.addListener(() { if (mounted) setState(() {}); });
      final ev = room.createListener();
      ev.on<RoomReconnectingEvent>((_) { if (mounted) setState(() => _reconnecting = true); });
      ev.on<RoomReconnectedEvent>((_) { if (mounted) setState(() => _reconnecting = false); });
      ev.on<RoomDisconnectedEvent>((_) { if (mounted && !_ending) setState(() => _err = 'Disconnected from class.'); });
      ev.on<DataReceivedEvent>((e) {
        if (!widget.host || e.topic != 'hand') return;
        try {
          final m = jsonDecode(utf8.decode(e.data)) as Map<String, dynamic>;
          if (mounted) setState(() => m['up'] == true ? _hands[e.participantIdentity] = '${m['name'] ?? 'Student'}' : _hands.remove(e.participantIdentity));
        } catch (_) {}
      });
      _room = room;
      _events = ev;
      await room.connect('${d['url']}', '${d['token']}');
      if (widget.host) {
        await room.localParticipant?.setCameraEnabled(true);
        await room.localParticipant?.setMicrophoneEnabled(true);
      }
    } catch (e) {
      _err = friendly(e);
    }
    if (mounted) setState(() => _connecting = false);
  }

  // Returns the video to show and whether it is shared slides.
  (VideoTrack?, bool) _pickVideo() {
    final room = _room;
    if (room == null) return (null, false);
    // Lecturer sees their own camera. Students see the lecturer (slides first if shared, then camera).
    final List<TrackPublication> pubs = widget.host
        ? <TrackPublication>[...?room.localParticipant?.videoTrackPublications]
        : <TrackPublication>[for (final p in room.remoteParticipants.values) ...p.videoTrackPublications];
    for (final p in pubs) {
      if (p.track != null && p.source == TrackSource.screenShareVideo) return (p.track as VideoTrack, true);
    }
    for (final p in pubs) {
      if (p.track != null && !p.muted) return (p.track as VideoTrack, false);
    }
    return (null, false);
  }

  Future<void> _toggleMic() async {
    _mic = !_mic;
    await _room?.localParticipant?.setMicrophoneEnabled(_mic);
    if (mounted) setState(() {});
  }

  Future<void> _toggleCam() async {
    _cam = !_cam;
    await _room?.localParticipant?.setCameraEnabled(_cam);
    if (mounted) setState(() {});
  }

  bool _backCamera = false;
  Future<void> _flip() async {
    final t = _room?.localParticipant?.videoTrackPublications.firstOrNull?.track;
    if (t is LocalVideoTrack) {
      _backCamera = !_backCamera;
      await t.setCameraPosition(_backCamera ? CameraPosition.back : CameraPosition.front);
    }
  }

  Future<void> _toggleHand() async {
    _handUp = !_handUp;
    final name = _room?.localParticipant?.name ?? 'Student';
    await _room?.localParticipant?.publishData(utf8.encode(jsonEncode({'up': _handUp, 'name': name})), reliable: true, topic: 'hand');
    if (mounted) setState(() {});
  }

  Future<void> _leave({bool end = false}) async {
    if (end) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: C.card2,
          title: const Text('End class for everyone?'),
          content: const Text('Students will be disconnected.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep going')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('End class'))],
        ),
      );
      if (ok != true) return;
      _ending = true;
      try { await api('POST', '/api/live/end', body: {'meetingId': widget.meetingId}); } catch (_) {}
    }
    _ending = true;
    await _room?.disconnect();
    if (!mounted) return;
    if (widget.onLeave != null) { widget.onLeave!(); } else { Navigator.of(context).maybePop(); }
  }

  @override
  void dispose() {
    _events?.dispose();
    _room?.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Widget _round(IconData icon, VoidCallback onTap, {Color bg = const Color(0x99000000), bool on = true}) => Material(
        color: on ? bg : Colors.white,
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.all(14), child: Icon(icon, color: on ? Colors.white : Colors.black, size: 24))),
      );

  @override
  Widget build(BuildContext context) {
    final (track, isSlides) = _pickVideo();
    final cover = _fitCover ?? !isSlides;
    final viewers = (_room?.remoteParticipants.length ?? 0) + (widget.host ? 0 : -1);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _leave(); },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          if (track != null)
            VideoTrackRenderer(track, fit: cover ? VideoViewFit.cover : VideoViewFit.contain, mirrorMode: VideoViewMirrorMode.off)
          else
            Center(child: Text(_err.isNotEmpty ? '' : _connecting ? 'Joining class…' : (widget.host ? 'Starting camera…' : 'Waiting for the lecturer…'), style: const TextStyle(color: Colors.white70, fontSize: 18))),
          // Top bar: title, live badge, count
          Positioned(
            top: 0, left: 0, right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xAA000000), Color(0x00000000)])),
              child: Row(children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(999)), child: const Text('LIVE', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                const SizedBox(width: 12),
                Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                if (widget.host) Text('${_room?.remoteParticipants.length ?? 0} watching', style: const TextStyle(color: Colors.white70)),
                if (widget.host && _hands.isNotEmpty) ...[const SizedBox(width: 12), Text('✋ ${_hands.values.join(', ')}', style: const TextStyle(color: Colors.amber))],
                if (!widget.host && viewers > 0) Text('$viewers others', style: const TextStyle(color: Colors.white70)),
              ]),
            ),
          ),
          if (_reconnecting) const Positioned(top: 60, left: 0, right: 0, child: Center(child: Text('Poor connection, reconnecting…', style: TextStyle(color: Colors.amber)))),
          if (_err.isNotEmpty)
            Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_err, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
              const SizedBox(height: 16),
              Row(mainAxisSize: MainAxisSize.min, children: [
                FilledButton(onPressed: _connect, child: const Text('Try again')),
                const SizedBox(width: 12),
                TextButton(onPressed: () => _leave(), child: const Text('Leave')),
              ]),
            ])),
          // Controls
          Positioned(
            bottom: 18, left: 0, right: 0,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (widget.host) ...[
                _round(_mic ? Icons.mic_rounded : Icons.mic_off_rounded, _toggleMic, on: _mic),
                const SizedBox(width: 14),
                _round(_cam ? Icons.videocam_rounded : Icons.videocam_off_rounded, _toggleCam, on: _cam),
                const SizedBox(width: 14),
                _round(Icons.cameraswitch_rounded, _flip),
                const SizedBox(width: 14),
                _round(Icons.call_end_rounded, () => _leave(end: true), bg: C.red),
              ] else ...[
                _round(Icons.front_hand_rounded, _toggleHand, on: !_handUp),
                const SizedBox(width: 14),
                _round(cover ? Icons.fit_screen_rounded : Icons.crop_free_rounded, () => setState(() => _fitCover = !cover)),
                const SizedBox(width: 14),
                _round(Icons.logout_rounded, () => _leave(), bg: C.red),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
