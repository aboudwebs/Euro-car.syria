import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/tx.dart';

/// Pure-code luxury animated splash screen played once on cold app launch (~1.9s).
class AnimatedSplashScreen extends StatefulWidget {
  const AnimatedSplashScreen({super.key, required this.onCompleted});

  final VoidCallback onCompleted;

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _totalDuration = Duration(milliseconds: 1900);
  static const Duration _preloadGraceCap = Duration(milliseconds: 550);

  late final AnimationController _controller;
  late final Animation<double> _iconScale;
  late final Animation<double> _iconFade;
  late final List<_LetterMotion> _letters;
  late final Animation<double> _taglineFade;
  late final Animation<double> _taglineSlide;

  AppState? _listenedState;
  Timer? _preloadTimer;
  bool _animationDone = false;
  bool _notified = false;
  bool _graceStarted = false;
  bool _graceElapsed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _totalDuration);

    // Step 1 (0.0s - 0.6s): Icon scale-up (0.75 -> 1.0) + fade-in.
    _iconScale = Tween<double>(begin: 0.75, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.316, curve: Curves.easeOutBack),
      ),
    );
    _iconFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.24, curve: Curves.easeOut),
      ),
    );

    // Step 2 (0.4s - 1.1s): Letter-by-letter assembly for "EURO" from 4 directions.
    _letters = <_LetterMotion>[
      _LetterMotion.build(
        letter: 'E',
        controller: _controller,
        begin: 0.210,
        end: 0.484,
        offset: const Offset(-30, 0),
      ),
      _LetterMotion.build(
        letter: 'U',
        controller: _controller,
        begin: 0.242,
        end: 0.516,
        offset: const Offset(0, -24),
      ),
      _LetterMotion.build(
        letter: 'R',
        controller: _controller,
        begin: 0.274,
        end: 0.547,
        offset: const Offset(0, 24),
      ),
      _LetterMotion.build(
        letter: 'O',
        controller: _controller,
        begin: 0.305,
        end: 0.579,
        offset: const Offset(30, 0),
      ),
    ];

    // Step 3 (1.0s - 1.5s): Arabic tagline fade-in + subtle slide-up.
    final CurvedAnimation taglineCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.526, 0.789, curve: Curves.easeOutCubic),
    );
    _taglineFade = Tween<double>(begin: 0.0, end: 1.0).animate(taglineCurve);
    _taglineSlide = Tween<double>(begin: 14.0, end: 0.0).animate(taglineCurve);

    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        _animationDone = true;
        _evaluateCompletion();
      }
    });
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppState state = AppScope.read(context);
    if (_listenedState != state) {
      _listenedState?.removeListener(_evaluateCompletion);
      _listenedState = state;
      state.addListener(_evaluateCompletion);
    }
  }

  void _evaluateCompletion() {
    if (!mounted || !_animationDone || _notified) return;
    final AppState? state = _listenedState;
    if (state == null || state.status == SessionStatus.restoring) return;

    // Give an already-in-flight initial Home catalog load a brief grace window so signed-in users
    // land directly on populated cards without an abrupt skeleton jump, without blocking offline.
    final bool waitingHomeData =
        state.status == SessionStatus.signedIn && !state.partsLoaded && state.partsError == null;
    if (waitingHomeData && !_graceElapsed) {
      if (!_graceStarted) {
        _graceStarted = true;
        _preloadTimer = Timer(_preloadGraceCap, () {
          _graceElapsed = true;
          _evaluateCompletion();
        });
      }
      return;
    }

    _preloadTimer?.cancel();
    _notified = true;
    widget.onCompleted();
  }

  @override
  void dispose() {
    _preloadTimer?.cancel();
    _listenedState?.removeListener(_evaluateCompletion);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final List<Color> gradientColors = p.isDark
        ? const <Color>[Color(0xFF06080E), Color(0xFF0C1528), Color(0xFF06080E)]
        : const <Color>[Color(0xFFF6F9FF), Color(0xFFEEF3F9), Color(0xFFE3ECF7)];

    return Scaffold(
      backgroundColor: p.bg,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Subtle centered radial accent glow behind the brand mark.
            Center(
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      p.accent.withValues(alpha: p.isDark ? 0.16 : 0.10),
                      p.accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (BuildContext context, Widget? child) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          // Step 1: Full-bleed rounded-square icon with soft glow (no outer white padding box).
                          FadeTransition(
                            opacity: _iconFade,
                            child: Transform.scale(
                              scale: _iconScale.value,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: p.accent.withValues(alpha: p.isDark ? 0.30 : 0.18),
                                      blurRadius: 34,
                                      spreadRadius: 1,
                                    ),
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.16),
                                      blurRadius: 22,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: Image.asset(
                                    'branding/icon_1024.png',
                                    width: 108,
                                    height: 108,
                                    fit: BoxFit.cover,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 26),
                          // Step 2: 4-direction "E U R O" horizontal assembly (forced LTR so RTL never reverses letters).
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: _letters.map((_LetterMotion item) {
                                final double t = item.curve.value;
                                return Opacity(
                                  opacity: t.clamp(0.0, 1.0),
                                  child: Transform.translate(
                                    offset: Offset.lerp(item.startOffset, Offset.zero, t) ?? Offset.zero,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      child: Text(
                                        item.letter,
                                        style: TextStyle(
                                          color: p.text,
                                          fontSize: 30,
                                          fontWeight: FontWeight.w900,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(growable: false),
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Step 3: Arabic tagline reveal as a single smooth block.
                          Opacity(
                            opacity: _taglineFade.value.clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset(0, _taglineSlide.value),
                              child: Text(
                                'قطع غيار سيارتك بمكان واحد',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LetterMotion {
  const _LetterMotion({
    required this.letter,
    required this.curve,
    required this.startOffset,
  });

  factory _LetterMotion.build({
    required String letter,
    required AnimationController controller,
    required double begin,
    required double end,
    required Offset offset,
  }) {
    return _LetterMotion(
      letter: letter,
      curve: CurvedAnimation(
        parent: controller,
        curve: Interval(begin, end, curve: Curves.easeOutCubic),
      ),
      startOffset: offset,
    );
  }

  final String letter;
  final Animation<double> curve;
  final Offset startOffset;
}
