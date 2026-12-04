import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../api.dart';
import '../theme.dart';

// GenMeet's own live class room (LiveKit).
// Lecturer: camera + mic on, can end the class.
// Student: watch and listen only. The server gives students a token that cannot publish.
// If the lecturer shares a screen (from the web page), it fills the screen and the lecturer's camera
// becomes a small movable window. Landscape is forced while the class is open.
class LiveClassScreen extends StatefulWidget {
  const LiveClassScreen({super.key, required this.meetingId, required this.title, required this.host, this.onLeave});
  final String meetingId, title;
  final bool host;
  final VoidCallback? onLeave; // used when this screen was the first screen (opened from the ringing alert)
  @override
  State<LiveClassScreen> createState() => _LiveClassState();
}

class _LiveClassState extends State<LiveClassScreen> {
  Room? _room;
  EventsListener<RoomEvent>? _events;
  String _err = '', _hostUid = '';
  bool _connecting = true, _reconnecting = false, _mic = true, _cam = true, _ending = false;
  bool _audioOnly = false, _controls = true, _backCamera = false, _handUp = false;
  bool? _fitCover; // null = automatic (cover for the camera, contain for shared screens)
  double _pipRight = 16, _pipBottom = 84;
  Timer? _hideTimer;
  final Map<String, String> _hands = {}; // identity -> name, the lecturer sees who raised a hand

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _connect();
    _autoHide();
  }

  void _autoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 5), () { if (mounted && _err.isEmpty) setState(() => _controls = false); });
  }

  void _tap() {
    setState(() => _controls = !_controls);
    if (_controls) _autoHide();
  }

  // Android 12+ needs "nearby devices" allowed at runtime or audio routing can crash the call.
  Future<void> _permissions() async {
    try {
      await <Permission>[Permission.bluetoothConnect, if (widget.host) Permission.camera, if (widget.host) Permission.microphone].request();
    } catch (_) {}
  }

  Future<void> _connect() async {
    setState(() { _connecting = true; _err = ''; });
    try {
      await _permissions();
      final d = await api('POST', '/api/live/token', body: {'meetingId': widget.meetingId});
      _hostUid = '${d['hostUid'] ?? ''}';
      final room = Room(
        roomOptions: RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          // Light on weak phones and on students' data: 540p, 24 fps, one quality layer.
          defaultCameraCaptureOptions: const CameraCaptureOptions(params: VideoParametersPresets.h540_169),
          defaultVideoPublishOptions: VideoPublishOptions(simulcast: false, videoEncoding: const VideoEncoding(maxBitrate: 800000, maxFramerate: 24)),
        ),
      );
      room.addListener(() { if (mounted) setState(() {}); });
      final ev = room.createListener();
      ev.on<RoomReconnectingEvent>((_) { if (mounted) setState(() => _reconnecting = true); });
      ev.on<RoomReconnectedEvent>((_) { if (mounted) setState(() => _reconnecting = false); });
      ev.on<RoomDisconnectedEvent>((_) { if (mounted && !_ending) setState(() { _err = 'Disconnected from class.'; _controls = true; }); });
      ev.on<TrackPublishedEvent>((e) { if (_audioOnly && e.publication.kind == TrackType.VIDEO) e.publication.unsubscribe(); });
      ev.on<DataReceivedEvent>((e) {
        if (!widget.host || e.topic != 'hand') return;
        try {
          final m = jsonDecode(utf8.decode(e.data)) as Map<String, dynamic>;
          final who = e.participantIdentity;
          if (mounted) setState(() => m['up'] == true ? _hands[who] = '${m['name'] ?? 'Student'}' : _hands.remove(who));
        } catch (_) {}
      });
      _room = room;
      _events = ev;
      await room.connect('${d['url']}', '${d['token']}');
      if (widget.host) {
        await room.localParticipant?.setMicrophoneEnabled(true);
        await room.localParticipant?.setCameraEnabled(true);
      }
    } catch (e) {
      _err = friendly(e);
      _controls = true;
    }
    if (mounted) setState(() => _connecting = false);
  }

  // What to show: the shared screen (if any) and the lecturer's camera. The lecturer's phone camera wins over their main camera.
  (VideoTrack?, VideoTrack?) _stage() {
    final room = _room;
    if (room == null || _hostUid.isEmpty) return (null, null);
    final all = <Participant<TrackPublication>>[];
    final lp = room.localParticipant;
    if (lp != null) all.add(lp);
    all.addAll(room.remoteParticipants.values);
    final mine = all.where((p) => p.identity == _hostUid || p.identity == '${_hostUid}-cam').toList();
    mine.sort((a, b) => (b.identity.endsWith('-cam') ? 1 : 0) - (a.identity.endsWith('-cam') ? 1 : 0));
    VideoTrack? screen, cam;
    for (final p in mine) {
      for (final pub in p.videoTrackPublications) {
        if (pub.track == null || pub.muted) continue;
        if (pub.source == TrackSource.screenShareVideo) { screen ??= pub.track as VideoTrack; }
        else if (pub.source == TrackSource.camera) { cam ??= pub.track as VideoTrack; }
      }
    }
    return (screen, cam);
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

  // Audio only: keep the lecturer's voice, stop receiving video. Saves a lot of data on weak networks.
  Future<void> _toggleAudioOnly() async {
    _audioOnly = !_audioOnly;
    final room = _room;
    if (room != null) {
      for (final p in room.remoteParticipants.values) {
        for (final pub in p.videoTrackPublications) {
          try { _audioOnly ? await pub.unsubscribe() : await pub.subscribe(); } catch (_) {}
        }
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _leave({bool end = false}) async {
    if (_ending) return;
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
    }
    setState(() => _ending = true);
    if (end) {
      try { await api('POST', '/api/live/end', body: {'meetingId': widget.meetingId}).timeout(const Duration(seconds: 8)); } catch (_) {}
    }
    // Leave the screen first; the heavy camera and network shutdown happens in the background (dispose).
    if (!mounted) return;
    if (widget.onLeave != null) { widget.onLeave!(); } else { Navigator.of(context).maybePop(); }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    final room = _room, ev = _events;
    _room = null; _events = null;
    // Shut down off the main flow so a weak phone does not freeze while the camera stops.
    Future(() async {
      try { await ev?.dispose(); } catch (_) {}
      try { await room?.disconnect(); } catch (_) {}
      try { await room?.dispose(); } catch (_) {}
    });
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Widget _round(IconData icon, VoidCallback onTap, {Color bg = const Color(0x99000000), bool on = true}) => Material(
        color: on ? bg : Colors.white,
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: () { onTap(); _autoHide(); }, child: Padding(padding: const EdgeInsets.all(14), child: Icon(icon, color: on ? Colors.white : Colors.black, size: 24))),
      );

  Widget _quality() {
    final q = _room?.localParticipant?.connectionQuality ?? ConnectionQuality.unknown;
    final (String label, Color color) = switch (q) {
      ConnectionQuality.excellent => ('Strong', Colors.greenAccent),
      ConnectionQuality.good => ('Good', Colors.lightGreenAccent),
      ConnectionQuality.poor => ('Weak', Colors.amber),
      ConnectionQuality.lost => ('Lost', Colors.redAccent),
      _ => ('', Colors.white54),
    };
    if (label.isEmpty) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.signal_cellular_alt_rounded, size: 16, color: color), const SizedBox(width: 4), Text(label, style: TextStyle(color: color, fontSize: 12))]);
  }

  @override
  Widget build(BuildContext context) {
    final (screen, cam) = _stage();
    final main = screen ?? cam;
    final cover = _fitCover ?? (screen == null);
    final watching = (_room?.remoteParticipants.values.where((p) => p.identity != _hostUid && !p.identity.endsWith('-cam')).length ?? 0);
    final showBar = _controls || _err.isNotEmpty;
    final showVideo = main != null && (!_audioOnly || widget.host);
    final waitText = _err.isNotEmpty ? '' : _ending ? 'Leaving…' : _connecting ? 'Joining class…' : (widget.host ? 'Starting camera…' : 'Waiting for the lecturer…');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _leave(); },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          child: Stack(fit: StackFit.expand, children: [
            if (showVideo)
              VideoTrackRenderer(main!, fit: cover ? VideoViewFit.cover : VideoViewFit.contain, mirrorMode: VideoViewMirrorMode.off)
            else
              Center(child: Text(_audioOnly && !widget.host ? 'Audio only. Video is off to save data.' : waitText, style: const TextStyle(color: Colors.white70, fontSize: 18))),
            // Lecturer camera as a small movable window when a screen is being shared.
            if (screen != null && cam != null && !_audioOnly)
              Positioned(
                right: _pipRight, bottom: _pipBottom,
                child: GestureDetector(
                  onPanUpdate: (d) => setState(() { _pipRight = (_pipRight - d.delta.dx).clamp(0, 600); _pipBottom = (_pipBottom - d.delta.dy).clamp(0, 300); }),
                  child: Container(
                    width: 190, height: 107,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white54, width: 2)),
                    clipBehavior: Clip.antiAlias,
                    child: VideoTrackRenderer(cam, fit: VideoViewFit.cover, mirrorMode: VideoViewMirrorMode.off),
                  ),
                ),
              ),
            // Top bar
            AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              top: showBar ? 0 : -90, left: 0, right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xAA000000), Color(0x00000000)])),
                child: Row(children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(999)), child: const Text('LIVE', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                  const SizedBox(width: 12),
                  Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                  _quality(),
                  const SizedBox(width: 12),
                  if (widget.host) Text('$watching watching', style: const TextStyle(color: Colors.white70)),
                  if (widget.host && _hands.isNotEmpty) ...[const SizedBox(width: 12), Text('✋ ${_hands.values.join(', ')}', style: const TextStyle(color: Colors.amber))],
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
            AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              bottom: showBar ? 18 : -90, left: 0, right: 0,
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
                  _round(_audioOnly ? Icons.videocam_off_rounded : Icons.headphones_rounded, _toggleAudioOnly, on: !_audioOnly),
                  const SizedBox(width: 14),
                  _round(cover ? Icons.fit_screen_rounded : Icons.crop_free_rounded, () => setState(() => _fitCover = !cover)),
                  const SizedBox(width: 14),
                  _round(Icons.logout_rounded, () => _leave(), bg: C.red),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
