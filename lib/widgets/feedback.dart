// Status chips, banners, empty states and loading blocks.

import 'package:flutter/material.dart' hide Text;

import '../core/i18n.dart';
import '../core/labels.dart';
import '../theme/palette.dart';
import 'inputs.dart';
import 'tx.dart';

/// A small status pill: a tinted fill and hairline border in the tone colour (the web app's status badges).
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final Color color = p.toneColor(tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

enum NoticeKind { info, success, warning, error }

/// A message box with an icon, used for errors, confirmations and hints (rounded 16, tinted fill and border).
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.message,
    this.kind = NoticeKind.info,
    this.onRetry,
    this.onDismiss,
    this.retryLabel = 'إعادة المحاولة',
  });

  final String message;
  final NoticeKind kind;
  final VoidCallback? onRetry;
  final VoidCallback? onDismiss;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final Color color;
    final Color ink;
    final IconData icon;
    switch (kind) {
      case NoticeKind.success:
        color = p.ok;
        ink = p.ok;
        icon = Icons.check_circle_outline_rounded;
      case NoticeKind.warning:
        color = p.warn;
        ink = p.warn;
        icon = Icons.warning_amber_rounded;
      case NoticeKind.error:
        color = p.err;
        ink = p.errText;
        icon = Icons.error_outline_rounded;
      case NoticeKind.info:
        color = p.accent;
        ink = p.text.withValues(alpha: 0.85);
        icon = Icons.info_outline_rounded;
    }
    final VoidCallback? retry = onRetry;
    final VoidCallback? dismiss = onDismiss;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 6, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, color: kind == NoticeKind.info ? p.primary : ink, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    message,
                    style: TextStyle(color: ink, fontSize: 14, height: 1.5),
                  ),
                ),
              ),
              if (retry != null)
                TextButton(
                  onPressed: retry,
                  child: Text(retryLabel, style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                ),
              if (dismiss != null)
                IconButton(
                  onPressed: dismiss,
                  tooltip: tr('إغلاق'),
                  icon: Icon(Icons.close_rounded, color: p.muted, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown when a list has nothing to display. The action (if any) tells the user what to do next.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final String? text = message;
    final String? label = actionLabel;
    final VoidCallback? action = onAction;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.accent.withValues(alpha: 0.12),
              border: Border.all(color: p.accent.withValues(alpha: 0.25)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Icon(icon, size: 34, color: p.primary),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (text != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 14, height: 1.55),
            ),
          ],
          if (label != null && action != null) ...<Widget>[
            const SizedBox(height: 18),
            PrimaryButton(label: label, onPressed: action, compact: true),
          ],
        ],
      ),
    );
  }
}

/// Native Flutter skeleton used while remote content is loading.
/// It follows the app palette and replaces the old centered spinner.
class LoadingBlock extends StatefulWidget {
  const LoadingBlock({super.key, required this.message});

  final String message;

  @override
  State<LoadingBlock> createState() => _LoadingBlockState();
}

class _LoadingBlockState extends State<LoadingBlock> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _line(Palette p, {double? width, required double height, double radius = 8}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: p.glass2,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  Widget _partCard(Palette p, int index) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[p.surfaceTop, p.surfaceBottom],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: p.glass2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.line),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _line(p, width: index == 1 ? 76 : 92, height: 9),
                      const SizedBox(height: 10),
                      _line(p, width: double.infinity, height: 14, radius: 6),
                      const SizedBox(height: 7),
                      _line(p, width: index == 2 ? 104 : 132, height: 14, radius: 6),
                      const SizedBox(height: 10),
                      _line(p, width: 92, height: 9),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              _line(p, width: 82, height: 19, radius: 6),
              const Spacer(),
              Container(
                width: 112,
                height: 36,
                decoration: BoxDecoration(
                  color: p.glass2,
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? child) {
              final double shift = -1.6 + (_controller.value * 3.2);
              return ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (Rect bounds) => LinearGradient(
                  begin: Alignment(shift, 0),
                  end: Alignment(shift + 1.15, 0),
                  colors: <Color>[
                    p.glass2,
                    p.glass1,
                    p.accent.withValues(alpha: p.isDark ? 0.20 : 0.13),
                    p.glass1,
                    p.glass2,
                  ],
                  stops: const <double>[0, 0.28, 0.5, 0.72, 1],
                ).createShader(bounds),
                child: child,
              );
            },
            child: Column(
              children: <Widget>[
                for (int index = 0; index < 3; index++) ...<Widget>[
                  _partCard(p, index),
                  if (index != 2) const SizedBox(height: 12),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              widget.message,
              style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
