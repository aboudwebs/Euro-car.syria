import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Plays the bundled intro video (`assets/videos/euro_splash.mp4`) once on cold launch,
/// fading smoothly into the main app or welcome screen with a safety fallback timer.
class EuroSplashScreen extends StatefulWidget {
  const EuroSplashScreen({
    super.key,
    required this.onFinished,
    this.safetyTimeout = const Duration(seconds: 5),
  });

  final VoidCallback onFinished;
  final Duration safetyTimeout;

  @override
  State<EuroSplashScreen> createState() => _EuroSplashScreenState();
}

class _EuroSplashScreenState extends State<EuroSplashScreen> {
  static const Color _bgColor = Color(0xFF040A18);
  static const String _videoAsset = 'assets/videos/euro_splash.mp4';
  static const Duration _fadeOutDuration = Duration(milliseconds: 350);

  VideoPlayerController? _controller;
  Timer? _safetyTimer;
  Timer? _exitTimer;
  bool _ready = false;
  bool _exiting = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _safetyTimer = Timer(widget.safetyTimeout, _beginExit);
    unawaited(_initVideo());
  }

  Future<void> _initVideo() async {
    try {
      final VideoPlayerController controller = VideoPlayerController.asset(_videoAsset);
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
      // On platforms/test environments without a native video player, let the
      // seamless #040A18 backdrop fade out cleanly via a short fallback.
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
    final double aspect = canRenderVideo ? controller.value.aspectRatio : 16 / 9;

    return Scaffold(
      backgroundColor: _bgColor,
      body: AnimatedOpacity(
        opacity: _exiting ? 0.0 : 1.0,
        duration: _fadeOutDuration,
        curve: Curves.easeOut,
        child: ColoredBox(
          color: _bgColor,
          child: Center(
            child: AnimatedOpacity(
              opacity: canRenderVideo ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: canRenderVideo
                  ? FractionallySizedBox(
                      widthFactor: 0.72,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: AspectRatio(
                            aspectRatio: aspect,
                            child: VideoPlayer(controller),
                          ),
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
