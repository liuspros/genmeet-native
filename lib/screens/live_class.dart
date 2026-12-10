import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../api.dart';
import '../config.dart';
import '../logos.dart';
import '../pip.dart';
import '../theme.dart';
import '../whiteboard.dart';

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
  String _quality = 'auto'; // what this student receives: auto, data, standard, hd or audio
  bool get _audioOnly => _quality == 'audio';
  bool _controls = true, _backCamera = false, _handUp = false;
  bool? _fitCover; // null = automatic (cover for the camera, contain for shared screens)
  double _pipRight = 16, _pipBottom = 84;
  Timer? _hideTimer;
  final Map<String, String> _hands = {}; // identity -> name, the lecturer sees who raised a hand
  Map<String, dynamic>? _poll;
  final BoardStore _board = BoardStore();
  bool _boardLoaded = false;
  int? _myVote;
  bool _pollUi = false;
  int? _slideLocal; // a student browsing slides on their own (null = follow the lecturer)
  String _note = '', _lastPrefetch = '';
  Timer? _noteTimer;

  void _say(String m) {
    _noteTimer?.cancel();
    setState(() => _note = m);
    _noteTimer = Timer(const Duration(seconds: 6), () { if (mounted) setState(() => _note = ''); });
  }

  void _onPip() { if (mounted) setState(() {}); }

  // Back arrow: keep the class playing in a floating window and go to another app.
  Future<void> _minimize() async {
    final ok = await Pip.enter();
    if (!ok && mounted) _say('Picture in picture is not available on this phone.');
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    Pip.setReady(true); // leaving the app floats the class
    Pip.inPip.addListener(_onPip);
    SharedPreferences.getInstance().then((sp) { final q = sp.getString('gm_quality'); if (q != null && mounted) setState(() => _quality = q); }).catchError((_) {});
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
          adaptiveStream: !widget.host,
          dynacast: true,
          // Light on weak phones and on students' data: 540p, 24 fps, one quality layer.
          defaultCameraCaptureOptions: const CameraCaptureOptions(params: VideoParametersPresets.h540_169),
          defaultVideoPublishOptions: VideoPublishOptions(simulcast: true, videoEncoding: const VideoEncoding(maxBitrate: 800000, maxFramerate: 24), videoSimulcastLayers: [VideoParametersPresets.h216_169, VideoParametersPresets.h360_169]),
        ),
      );
      room.addListener(() { if (mounted) setState(() {}); });
      final ev = room.createListener();
      ev.on<RoomReconnectingEvent>((_) { if (mounted) setState(() => _reconnecting = true); });
      ev.on<RoomReconnectedEvent>((_) { if (mounted) setState(() => _reconnecting = false); });
      ev.on<RoomDisconnectedEvent>((_) { if (mounted && !_ending) setState(() { _err = 'Disconnected from class.'; _controls = true; }); });
      ev.on<TrackPublishedEvent>((_) => _applyQuality());
      ev.on<TrackSubscribedEvent>((_) => _applyQuality());
      ev.on<DataReceivedEvent>((e) {
        try {
          final m = jsonDecode(utf8.decode(e.data)) as Map<String, dynamic>;
          if (e.topic == 'wb' && !widget.host) {
            _board.apply(m);
          } else if (e.topic == 'hand' && widget.host) {
            final who = e.participantIdentity;
            if (mounted) setState(() => m['up'] == true ? _hands[who] = '${m['name'] ?? 'Student'}' : _hands.remove(who));
          } else if (e.topic == 'poll' && m['t'] == 'poll' && mounted) {
            final poll = Map<String, dynamic>.from(m['poll'] as Map);
            setState(() {
              _poll = poll;
              if (!widget.host) { if (poll['status'] == 'open') _myVote = null; _pollUi = true; _controls = true; }
            });
          }
        } catch (_) {}
      });
      // The lecturer let this student speak (or took it back).
      ev.on<ParticipantPermissionsUpdatedEvent>((e) {
        if (widget.host || e.participant != _room?.localParticipant || !mounted) return;
        setState(() { if (e.permissions.canPublish) { _handUp = false; } });
        if (e.permissions.canPublish) {
          _say('The lecturer let you speak. Use headphones, then tap the microphone.');
          _room?.localParticipant?.publishData(utf8.encode(jsonEncode({'up': false, 'name': _room?.localParticipant?.name ?? 'Student'})), reliable: true, topic: 'hand');
        }
      });
      ev.on<ParticipantMetadataUpdatedEvent>((_) { if (mounted) setState(() {}); });
      _room = room;
      _events = ev;
      await room.connect('${d['url']}', '${d['token']}');
      if (widget.host) {
        await room.localParticipant?.setMicrophoneEnabled(true);
        await room.localParticipant?.setCameraEnabled(true);
        room.localParticipant?.setMetadata(jsonEncode({'cam': 'webcam', 'q': 'std', 'mirror': true}));
      } else {
        _applyQuality();
      }
      try {
        final r = await api('POST', '/api/live/poll', body: {'action': 'get', 'meetingId': widget.meetingId});
        if (r['poll'] != null && mounted) {
          final poll = Map<String, dynamic>.from(r['poll'] as Map);
          setState(() {
            _poll = poll;
            _myVote = r['myVote'] is num ? (r['myVote'] as num).toInt() : null;
            if (!widget.host && poll['status'] == 'open' && _myVote == null) _pollUi = true;
          });
        }
      } catch (_) {}
    } catch (e) {
      _err = friendly(e);
      _controls = true;
    }
    if (mounted) setState(() => _connecting = false);
  }

  Future<void> _loadBoard() async {
    _boardLoaded = true;
    try {
      final r = await api('POST', '/api/live/board', body: {'action': 'get', 'meetingId': widget.meetingId});
      if (r['board'] != null && mounted) _board.load(r['board'] as Map);
    } catch (_) { _boardLoaded = false; }
  }

  Map<String, dynamic> _meta() {
    final room = _room;
    if (room == null) return {};
    for (final p in room.remoteParticipants.values) {
      if (p.identity == _hostUid) {
        try { final m = p.metadata; if (m != null && m.isNotEmpty) return jsonDecode(m) as Map<String, dynamic>; } catch (_) {}
      }
    }
    return {};
  }

  // What to show: the shared screen, the camera the lecturer chose, and the slide page (if slides are on).
  (VideoTrack?, VideoTrack?, Map<String, dynamic>?) _stage() {
    final room = _room;
    if (room == null || _hostUid.isEmpty) return (null, null, null);
    final all = <Participant<TrackPublication>>[];
    final lp = room.localParticipant;
    if (lp != null) all.add(lp);
    all.addAll(room.remoteParticipants.values);
    final mine = all.where((p) => p.identity == _hostUid || p.identity == '${_hostUid}-cam').toList();
    final meta = _meta();
    VideoTrack? screen, hostCam, phoneCam;
    for (final p in mine) {
      final isPhone = p.identity.endsWith('-cam');
      for (final pub in p.videoTrackPublications) {
        if (pub.track == null || pub.muted) continue;
        if (pub.source == TrackSource.screenShareVideo) { screen ??= pub.track as VideoTrack; }
        else if (pub.source == TrackSource.camera) { if (isPhone) { phoneCam ??= pub.track as VideoTrack; } else { hostCam ??= pub.track as VideoTrack; } }
      }
    }
    final pref = meta['cam'];
    final cam = pref == 'phone' ? phoneCam : pref == 'webcam' ? hostCam : pref == 'off' ? null : (phoneCam ?? hostCam);
    final slide = meta['slide'] is Map ? Map<String, dynamic>.from(meta['slide'] as Map) : null;
    return (screen, cam, slide);
  }

  Future<void> _toggleMic() async {
    _mic = !_mic;
    await _room?.localParticipant?.setMicrophoneEnabled(_mic);
    if (mounted) setState(() {});
  }

  Future<void> _studentMic() async {
    try {
      final lp = _room?.localParticipant;
      if (lp == null) return;
      if (!lp.isMicrophoneEnabled()) await Permission.microphone.request();
      await lp.setMicrophoneEnabled(!lp.isMicrophoneEnabled());
      if (mounted) setState(() {});
    } catch (e) { _say(friendly(e)); }
  }

  Future<void> _vote(int i) async {
    try {
      await api('POST', '/api/live/poll', body: {'action': 'vote', 'meetingId': widget.meetingId, 'pollId': _poll?['id'], 'choice': i});
      if (mounted) setState(() => _myVote = i);
    } catch (e) { _say(friendly(e)); }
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

  // Student quality: Auto lets the app decide. Data saver, Standard and HD ask for that picture size. Audio only stops the video.
  Future<void> _applyQuality() async {
    final room = _room;
    if (room == null || widget.host || !mounted) return;
    final hd = _meta()['q'] == 'hd';
    VideoQuality? target;
    switch (_quality) {
      case 'data': target = VideoQuality.LOW; break;
      case 'standard': target = hd ? VideoQuality.MEDIUM : VideoQuality.HIGH; break;
      case 'hd': target = VideoQuality.HIGH; break;
    }
    final mq = MediaQuery.of(context);
    final dims = VideoDimensions((mq.size.width * mq.devicePixelRatio).round(), (mq.size.height * mq.devicePixelRatio).round());
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        try {
          if (_quality == 'audio') { await pub.unsubscribe(); continue; }
          await pub.subscribe();
          if (target == null) { await pub.setVideoDimensions(dims); } else { await pub.setVideoQuality(target); }
        } catch (_) {}
      }
    }
  }

  Future<void> _pickQuality() async {
    final hd = _meta()['q'] == 'hd';
    final options = <(String, String)>[('auto', 'Auto'), ('data', 'Data saver'), ('standard', 'Standard'), if (hd) ('hd', 'HD'), ('audio', 'Audio only')];
    final pick = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        backgroundColor: C.card2,
        title: const Text('Video quality'),
        children: [
          for (final o in options)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, o.$1), child: Row(children: [Expanded(child: Text(o.$2, style: TextStyle(fontSize: 16, fontWeight: _quality == o.$1 ? FontWeight.w700 : FontWeight.w400))), if (_quality == o.$1) const Icon(Icons.check_rounded, size: 20)])),
          if (_quality == 'auto') const Padding(padding: EdgeInsets.fromLTRB(24, 8, 24, 4), child: Text('Auto picks the best picture your connection can handle.', style: TextStyle(color: Colors.white60, fontSize: 13))),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    setState(() => _quality = pick);
    SharedPreferences.getInstance().then((sp) => sp.setString('gm_quality', pick)).catchError((_) => true);
    _applyQuality();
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
    Pip.setReady(false);
    Pip.inPip.removeListener(_onPip);
    _hideTimer?.cancel();
    _noteTimer?.cancel();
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

  Widget _connectionQualityBadge() {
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

  List<Widget> _pollBody() {
    final poll = _poll!;
    final options = (poll['options'] as List).map((e) => '$e').toList();
    if (poll['status'] == 'open') {
      if (_myVote == null) {
        return [for (var i = 0; i < options.length; i++) Padding(padding: const EdgeInsets.only(right: 8, bottom: 8), child: SizedBox(width: double.infinity, child: FilledButton.tonal(style: FilledButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(14)), onPressed: () => _vote(i), child: Text(options[i], style: const TextStyle(fontSize: 15)))))];
      }
      return [Padding(padding: const EdgeInsets.only(right: 8), child: Text('Thanks, your vote is in: ${options[_myVote!]}. Results appear when the lecturer closes the poll.', style: const TextStyle(color: Colors.white70)))];
    }
    final counts = ((poll['counts'] as List?) ?? []).map((e) => (e as num).toInt()).toList();
    final total = counts.fold<int>(0, (a, b) => a + b);
    return [
      for (var i = 0; i < options.length; i++)
        Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(children: [
              Container(height: 44, color: const Color(0xFF26262C)),
              FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: total == 0 ? 0 : (i < counts.length ? counts[i] : 0) / total, child: Container(height: 44, color: const Color(0x662A5BFF))),
              Container(height: 44, padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.centerLeft, decoration: _myVote == i ? BoxDecoration(border: Border.all(color: Colors.greenAccent, width: 2), borderRadius: BorderRadius.circular(12)) : null, child: Row(children: [Expanded(child: Text(options[i])), Text(total == 0 ? '0%' : '${((i < counts.length ? counts[i] : 0) * 100 / total).round()}%', style: const TextStyle(fontWeight: FontWeight.w700))])),
            ]),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    var (screen, cam, slide) = _stage();
    // The lecturer's own preview comes straight from this phone, as in camera mode.
    if (widget.host) {
      final Object? own = _room?.localParticipant?.videoTrackPublications.firstOrNull?.track;
      if (own is VideoTrack && _cam) cam = own;
    }
    final board = !widget.host && _meta()['board'] is Map ? _meta()['board'] as Map : null;
    if (board != null && !_boardLoaded) _loadBoard();
    final main = slide != null || board != null ? null : (screen ?? cam);
    final cover = _fitCover ?? (screen == null);
    final slideId = slide?['id'] as String?;
    final slideTotal = (slide?['t'] as num?)?.toInt() ?? 0;
    final slideLead = (slide?['n'] as num?)?.toInt() ?? 1;
    final slideN = widget.host ? slideLead : (_slideLocal ?? slideLead);
    if (slideId != null) {
      final key = '$slideId-$slideN';
      if (_lastPrefetch != key) {
        _lastPrefetch = key;
        for (var k = 1; k <= 2; k++) { if (slideN + k <= slideTotal) precacheImage(NetworkImage('$apiBase/api/live/slide/$slideId/${slideN + k}'), context).catchError((_) {}); }
      }
    }
    final canSpeak = !widget.host && (_room?.localParticipant?.permissions.canPublish ?? false);
    final micOn = _room?.localParticipant?.isMicrophoneEnabled() ?? false;
    final watching = (_room?.remoteParticipants.values.where((p) => p.identity != _hostUid && !p.identity.endsWith('-cam')).length ?? 0);
    final mirror = widget.host ? true : _meta()['mirror'] == true;
    final inPip = Pip.inPip.value; // in the floating window: video only
    final showBar = (_controls || _err.isNotEmpty) && !inPip;
    final showVideo = main != null && (!_audioOnly || widget.host);
    final needVote = !widget.host && _poll != null && _poll!['status'] == 'open' && _myVote == null;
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
            if (board != null)
              BoardView(store: _board, page: ((board['n'] as num?)?.toInt() ?? 1).clamp(1, 40) - 1)
            else if (slideId != null)
              InteractiveViewer(
                key: ValueKey('$slideId-$slideN'), minScale: 1, maxScale: 4,
                child: Container(color: Colors.white, alignment: Alignment.center, child: Image.network('$apiBase/api/live/slide/$slideId/$slideN', fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, __, ___) => const Text('Loading slide…', style: TextStyle(color: Colors.black54)))),
              )
            else if (showVideo)
              VideoTrackRenderer(main!, fit: cover ? VideoViewFit.cover : VideoViewFit.contain, mirrorMode: (screen == null && mirror) ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off)
            else
              Center(child: Text(_audioOnly && !widget.host ? 'Audio only. Video is off to save data.' : waitText, style: const TextStyle(color: Colors.white70, fontSize: 18))),
            // Lecturer camera as a small movable window when a screen is being shared.
            if (!inPip && (screen != null || slideId != null || board != null) && cam != null && !_audioOnly)
              Positioned(
                right: _pipRight, bottom: _pipBottom,
                child: GestureDetector(
                  onPanUpdate: (d) => setState(() { _pipRight = (_pipRight - d.delta.dx).clamp(0, 600); _pipBottom = (_pipBottom - d.delta.dy).clamp(0, 300); }),
                  child: Container(
                    width: 190, height: 107,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white54, width: 2)),
                    clipBehavior: Clip.antiAlias,
                    child: VideoTrackRenderer(cam, fit: VideoViewFit.cover, mirrorMode: mirror ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off),
                  ),
                ),
              ),
            // Slide pages: students can look back on their own, then return to the lecturer.
            if (!inPip && slideId != null && board == null)
              Positioned(
                top: 54, left: 0, right: 0,
                child: Center(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: const Color(0xCC1C1C21), borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!widget.host) IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left_rounded), onPressed: () => setState(() { final n = (slideN - 1).clamp(1, slideTotal); _slideLocal = n == slideLead ? null : n; })),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('$slideN / $slideTotal', style: const TextStyle(fontSize: 13))),
                    if (!widget.host) IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_right_rounded), onPressed: () => setState(() { final n = (slideN + 1).clamp(1, slideTotal); _slideLocal = n == slideLead ? null : n; })),
                    if (!widget.host && _slideLocal != null) TextButton(onPressed: () => setState(() => _slideLocal = null), child: const Text('Back to lecturer')),
                  ]),
                )),
              ),
            // Poll: a card that can be hidden, and a floating button that brings it back.
            if (!inPip && !widget.host && _poll != null && _pollUi)
              Center(child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.of(context).size.height * 0.72),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
                  decoration: BoxDecoration(color: const Color(0xF51C1C21), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white24)),
                  child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(_poll!['status'] == 'open' ? 'Quick poll' : 'Poll results', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const Spacer(),
                      IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => setState(() => _pollUi = false), tooltip: 'Hide'),
                    ]),
                    Padding(padding: const EdgeInsets.only(right: 8, bottom: 10), child: Text('${_poll!['q']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                    ..._pollBody(),
                  ])),
                ),
              )),
            if (!inPip && !widget.host && _poll != null && !_pollUi)
              Positioned(
                left: 16, bottom: 84,
                child: Stack(clipBehavior: Clip.none, children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: C.blue, foregroundColor: Colors.white),
                    onPressed: () => setState(() => _pollUi = true),
                    icon: const Icon(Icons.bar_chart_rounded, size: 20),
                    label: Text(needVote ? 'Vote' : 'Poll'),
                  ),
                  if (needVote) Positioned(top: -3, right: -3, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.amber, shape: BoxShape.circle, border: Border.all(color: Colors.black, width: 2)))),
                ]),
              ),
            if (!inPip && _note.isNotEmpty)
              Positioned(bottom: 84, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), margin: const EdgeInsets.symmetric(horizontal: 24), decoration: BoxDecoration(color: const Color(0xF21C1C21), borderRadius: BorderRadius.circular(14)), child: Text(_note, textAlign: TextAlign.center, style: const TextStyle(color: Colors.amber))))),
            // Top bar
            AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              top: showBar ? 0 : -90, left: 0, right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xAA000000), Color(0x00000000)])),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  GestureDetector(onTap: _minimize, child: Container(width: 36, height: 36, margin: const EdgeInsets.only(right: 12), decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle), child: const Icon(Icons.arrow_back_rounded, size: 20))),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(999)), child: const Text('LIVE', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                  const SizedBox(width: 12),
                  const Spacer(),
                  _connectionQualityBadge(),
                  const SizedBox(width: 12),
                  if (widget.host) Text('$watching watching', style: const TextStyle(color: Colors.white70)),
                  if (widget.host && _hands.isNotEmpty) ...[const SizedBox(width: 12), Text('✋ ${_hands.values.join(', ')}', style: const TextStyle(color: Colors.amber))],
                  const SizedBox(width: 12),
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: appMark(28)),
                ]),
                const SizedBox(height: 6),
                SizedBox(height: 22, child: _Marquee(widget.title)),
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
                  _round(Icons.picture_in_picture_alt_rounded, _minimize),
                  const SizedBox(width: 14),
                  _round(Icons.call_end_rounded, () => _leave(end: true), bg: C.red),
                ] else ...[
                  if (canSpeak) ...[_round(micOn ? Icons.mic_rounded : Icons.mic_off_rounded, _studentMic, on: !micOn), const SizedBox(width: 14)],
                  _round(Icons.front_hand_rounded, _toggleHand, on: !_handUp),
                  const SizedBox(width: 14),
                  _round(Icons.tune_rounded, _pickQuality, on: _quality == 'auto'),
                  const SizedBox(width: 14),
                  _round(cover ? Icons.fit_screen_rounded : Icons.crop_free_rounded, () => setState(() => _fitCover = !cover)),
                  const SizedBox(width: 14),
                  _round(Icons.picture_in_picture_alt_rounded, _minimize),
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

// A long title slides slowly back and forth with soft faded edges (like WhatsApp). A short title just sits there.
class _Marquee extends StatefulWidget {
  const _Marquee(this.text);
  final String text;
  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> {
  final _c = ScrollController();
  bool _alive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loop());
  }

  Future<void> _loop() async {
    while (_alive) {
      await Future.delayed(const Duration(milliseconds: 1500));
      if (!_alive || !_c.hasClients) continue;
      final max = _c.position.maxScrollExtent;
      if (max <= 0) continue;
      final ms = (max * 30).round().clamp(2500, 20000);
      await _c.animateTo(max, duration: Duration(milliseconds: ms), curve: Curves.easeInOut);
      await Future.delayed(const Duration(milliseconds: 1200));
      if (!_alive || !_c.hasClients) continue;
      await _c.animateTo(0, duration: Duration(milliseconds: ms), curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    _alive = false;
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, 0.06, 0.94, 1]).createShader(r),
        child: SingleChildScrollView(
          controller: _c,
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(widget.text, maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
        ),
      );
}
