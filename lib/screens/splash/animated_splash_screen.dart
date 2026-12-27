import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// Plays the splash intro video (`assets/videos/euro_intro.mp4`) once per cold
/// app launch, blending seamlessly into `#050A1B`.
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
  static const String introAsset = 'assets/videos/euro_intro.mp4';
  static const Duration safetyTimeout = Duration(seconds: 6);
  static const Duration _fadeOutDuration = Duration(milliseconds: 350);

  VideoPlayerController? _controller;
  Timer? _safetyTimer;
  Timer? _exitTimer;
  bool _initStarted = false;
  bool _ready = false;
  bool _exiting = false;
  bool _finished = false;

  String get selectedAsset => introAsset;
  Duration get activeSafetyTimeout => safetyTimeout;

  @override
  void initState() {
    super.initState();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).catchError((_) {}));
    _safetyTimer = Timer(safetyTimeout, _beginExit);
    unawaited(_initVideo());
  }

  Future<void> _initVideo() async {
    if (_initStarted || _controller != null) {
      return;
    }
    _initStarted = true;
    try {
      final VideoPlayerController controller = VideoPlayerController.asset(introAsset);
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
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).catchError((_) {}));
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
                  ? SizedBox.expand(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: videoSize.width,
                          height: videoSize.height,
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
