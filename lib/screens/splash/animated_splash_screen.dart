import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/session_store.dart';
import '../../state/app_state.dart';

/// Plays the first-launch 5s intro video (`assets/videos/euro_intro_5s.mp4`) once,
/// then plays the 2.5s short intro (`assets/videos/euro_intro_short_2.5s.mp4`) on
/// subsequent cold launches, blending seamlessly into `#050A1B`.
class EuroSplashScreen extends StatefulWidget {
  const EuroSplashScreen({
    super.key,
    required this.onFinished,
  });

  final VoidCallback onFinished;

  @override
  State<EuroSplashScreen> createState() => EuroSplashScreenState();
}

class EuroSplashScreenState extends State<EuroSplashScreen> {
  static const Color splashBackground = Color(0xFF050A1B);
  static const String seenFullSplashKey = 'has_seen_full_splash';
  static const String fullIntroAsset = 'assets/videos/euro_intro_5s.mp4';
  static const String shortIntroAsset = 'assets/videos/euro_intro_short_2.5s.mp4';
  static const Duration fullSafetyTimeout = Duration(seconds: 6);
  static const Duration shortSafetyTimeout = Duration(milliseconds: 3500);
  static const Duration _fadeOutDuration = Duration(milliseconds: 350);

  VideoPlayerController? _controller;
  Timer? _safetyTimer;
  Timer? _exitTimer;
  String _selectedAsset = fullIntroAsset;
  Duration _safetyDuration = fullSafetyTimeout;
  bool _ready = false;
  bool _exiting = false;
  bool _finished = false;

  String get selectedAsset => _selectedAsset;
  Duration get activeSafetyTimeout => _safetyDuration;

  @override
  void initState() {
    super.initState();
    _safetyTimer = Timer(fullSafetyTimeout, _beginExit);
    unawaited(_initVideo());
  }

  Future<void> _initVideo() async {
    final SessionStore store = AppScope.read(context).store;
    String? seen;
    try {
      seen = await store.read(seenFullSplashKey);
    } catch (_) {
      seen = null;
    }
    if (!mounted) return;

    final bool firstLaunch = seen != '1';
    final String asset = firstLaunch ? fullIntroAsset : shortIntroAsset;
    final Duration timeout = firstLaunch ? fullSafetyTimeout : shortSafetyTimeout;

    _selectedAsset = asset;
    _safetyDuration = timeout;
    _safetyTimer?.cancel();
    _safetyTimer = Timer(timeout, _beginExit);

    if (firstLaunch) {
      try {
        await store.write(seenFullSplashKey, '1');
      } catch (_) {
        // Ignore storage write failures; playback still proceeds cleanly.
      }
      if (!mounted) return;
    }

    try {
      final VideoPlayerController controller = VideoPlayerController.asset(asset);
      _controller = controller;
      controller.addListener(_onVideoTick);
      await controller.initialize();
      if (!mounted) return;
      await controller.setVolume(0);
      await controller.setLooping(false);
      await controller.play();
      if (!mounted) return;
      setState(() => _ready = true);
    } catch (_) {
      // Headless/test or unsupported platform fallback: blend out cleanly without blocking launch.
      if (!mounted) return;
      _safetyTimer?.cancel();
      _safetyTimer = Timer(const Duration(milliseconds: 1200), _beginExit);
    }
  }

  void _onVideoTick() {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !mounted || _exiting) return;
    final VideoPlayerValue value = controller.value;
    if (value.hasError) {
      _beginExit();
      return;
    }
    if (value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(milliseconds: 80)) {
      _beginExit();
    }
  }

  void _beginExit() {
    if (!mounted || _exiting) return;
    _safetyTimer?.cancel();
    setState(() => _exiting = true);
    _exitTimer = Timer(_fadeOutDuration, () {
      if (!mounted || _finished) return;
      _finished = true;
      widget.onFinished();
    });
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _exitTimer?.cancel();
    final VideoPlayerController? controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onVideoTick);
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    final Size videoSize = controller?.value.size ?? Size.zero;
    final bool canRenderVideo =
        _ready && controller != null && controller.value.isInitialized && videoSize.width > 0 && videoSize.height > 0;
    final double aspect = canRenderVideo && controller.value.aspectRatio > 0
        ? controller.value.aspectRatio
        : 9 / 16;

    return Scaffold(
      backgroundColor: splashBackground,
      body: AnimatedOpacity(
        opacity: _exiting ? 0.0 : 1.0,
        duration: _fadeOutDuration,
        curve: Curves.easeOut,
        child: ColoredBox(
          color: splashBackground,
          child: SizedBox.expand(
            child: AnimatedOpacity(
              opacity: canRenderVideo ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: canRenderVideo
                  ? FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: videoSize.width,
                        height: videoSize.height,
                        child: AspectRatio(
                          aspectRatio: aspect,
                          child: VideoPlayer(controller),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
