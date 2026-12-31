import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../core/support_contact.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/backdrop.dart';
import '../../widgets/inputs.dart';
import '../../widgets/panel.dart';
import '../../widgets/tx.dart';
import 'unified_auth_screen.dart';

/// Shown via pushReplacement right after a workshop completes SMS OTP verification.
class WorkshopPendingApprovalScreen extends StatefulWidget {
  const WorkshopPendingApprovalScreen({
    super.key,
    this.serverMessage,
    this.onBackToLogin,
  });

  final String? serverMessage;
  final VoidCallback? onBackToLogin;

  @override
  State<WorkshopPendingApprovalScreen> createState() =>
      _WorkshopPendingApprovalScreenState();
}

class _WorkshopPendingApprovalScreenState
    extends State<WorkshopPendingApprovalScreen> {
  SupportContactConfig? _supportConfig;
  bool _contactingSupport = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_prefetchSupportConfig());
    });
  }

  Future<void> _prefetchSupportConfig() async {
    try {
      final SupportContactConfig loaded =
          await fetchSupportContactConfig(AppScope.read(context).api);
      if (mounted) {
        setState(() => _supportConfig = loaded);
      }
    } catch (_) {
      // Keep silent during prefetch; tapping "تواصل مع الدعم" fetches live on demand.
    }
  }

  Future<void> _contactSupport() async {
    if (_contactingSupport) return;
    setState(() => _contactingSupport = true);
    try {
      await openSupportWhatsApp(
        context,
        api: AppScope.read(context).api,
        config: _supportConfig,
      );
    } finally {
      if (mounted) setState(() => _contactingSupport = false);
    }
  }

  void _goToLogin() {
    if (_contactingSupport) return;
    final VoidCallback? callback = widget.onBackToLogin;
    if (callback != null) {
      callback();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const UnifiedAuthScreen(initialLogin: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final String? customServerMessage = widget.serverMessage?.trim();

    return AppBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Panel(
                      radius: 22,
                      padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                      borderColor: p.primary.withValues(alpha: p.isDark ? 0.28 : 0.16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Center(
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: <Widget>[
                                Container(
                                  width: 82,
                                  height: 82,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: p.warn.withValues(alpha: p.isDark ? 0.16 : 0.12),
                                    border: Border.all(
                                      color: p.warn.withValues(alpha: 0.35),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.schedule_rounded,
                                    color: p.warn,
                                    size: 40,
                                  ),
                                ),
                                PositionedDirectional(
                                  bottom: -2,
                                  end: -2,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: p.ok,
                                      border: Border.all(
                                        color: p.panel,
                                        width: 2.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: p.ok.withValues(alpha: p.isDark ? 0.18 : 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: p.ok.withValues(alpha: 0.32),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 16,
                                    color: p.ok,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'تم التحقق من رقم الهاتف بنجاح',
                                    style: TextStyle(
                                      color: p.ok,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'حساب الورشة بانتظار التفعيل',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.text,
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'تم التحقق من رقمك بنجاح، وأصبح حساب الورشة الآن بانتظار التفعيل والمراجعة من قبل الإدارة.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.muted,
                              fontSize: 14.5,
                              height: 1.7,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (customServerMessage != null &&
                              customServerMessage.isNotEmpty &&
                              customServerMessage !=
                                  'تم إرسال طلب تسجيل الورشة للإدارة. سيتم تفعيل الحساب بعد مراجعة البيانات.') ...<Widget>[
                            const SizedBox(height: 10),
                            Text(
                              customServerMessage,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.muted,
                                fontSize: 13,
                                height: 1.55,
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          PrimaryButton(
                            label: 'تواصل مع الدعم',
                            icon: Icons.support_agent_rounded,
                            busy: _contactingSupport,
                            onPressed: _contactSupport,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _contactingSupport ? null : _goToLogin,
                      child: const Text('العودة لتسجيل الدخول'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
