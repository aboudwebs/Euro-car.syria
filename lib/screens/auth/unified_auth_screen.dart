
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../core/firebase_identity.dart';
import '../../core/models.dart';
import '../../core/referral.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/inputs.dart';
import '../../widgets/tx.dart';
import 'auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'workshop_pending_approval_screen.dart';

class UnifiedAuthScreen extends StatefulWidget {
  const UnifiedAuthScreen({
    super.key,
    this.initialReferral,
    this.initialLogin = false,
  });

  final ReferralInput? initialReferral;
  final bool initialLogin;

  @override
  State<UnifiedAuthScreen> createState() => _UnifiedAuthScreenState();
}

enum _Mode { welcome, login, register, registerOtp }

class _UnifiedAuthScreenState extends State<UnifiedAuthScreen>
    with SingleTickerProviderStateMixin {
  late final FirebaseIdentityService _firebase = FirebaseIdentityService();
  late final AnimationController _welcomeController;
  final _phone = TextEditingController();
  final _oldPassword = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _license = TextEditingController();
  final _city = TextEditingController(text: defaultGovernorate);
  final _spec = TextEditingController(text: 'Mercedes-Benz');
  final _referral = TextEditingController();
  final _otp = TextEditingController();
  String? _customerOtpToken;

  _Mode _mode = _Mode.welcome;
  String _role = 'workshop';
  String? _error;
  String? _notice;
  String? _pending;
  bool _busy = false;
  bool _firebaseAttemptStarted = false;
  bool _registrationFromLogin = false;
  ReferralInput? _signedReferral;

  @override
  void initState() {
    super.initState();
    _welcomeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 660),
    );
    final referral = widget.initialReferral;
    if (referral?.isSigned == true) {
      _signedReferral = referral;
      _referral.text = referral!.code;
      _mode = _Mode.register;
      _welcomeController.value = 1.0;
    } else if (widget.initialLogin) {
      _mode = _Mode.login;
      _welcomeController.value = 1.0;
    } else {
      _welcomeController.forward();
    }
  }

  @override
  void dispose() {
    _welcomeController.dispose();
    for (final controller in [_phone, _oldPassword, _password, _name, _license, _city, _spec, _referral, _otp]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _modeTo(_Mode mode) async {
    if (_busy) return;
    final bool hasFirebaseIdentity = _firebase.currentUser != null;
    if (hasFirebaseIdentity) {
      setState(() => _busy = true);
      try {
        await _firebase.signOut();
      } catch (_) {
        // A stale Firebase session must not be reused across a different auth flow.
      }
      if (!mounted) return;
    }
    setState(() {
      _busy = false;
      _mode = mode;
      _error = null;
      _notice = null;
      _pending = null;
      _registrationFromLogin = false;
      _firebaseAttemptStarted = false;
    });
    if (mode == _Mode.welcome) {
      _welcomeController.forward(from: 0.0);
    }
  }

  String _firebaseError(FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'بيانات الدخول غير صحيحة.';
      case 'weak-password':
        return 'كلمة المرور يجب أن تتكون من 6 أحرف على الأقل.';
      case 'credential-already-in-use':
        return 'رقم الهاتف مرتبط بهوية أخرى. تواصل مع الدعم لربط الحساب بأمان.';
      case 'invalid-phone-number':
        return 'أدخل رقم هاتف سوري صحيحاً مع رمز الدولة.';
      case 'too-many-requests':
        return 'محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.';
      case 'operation-not-allowed':
        return error.message?.trim().isNotEmpty == true ? error.message! : 'طريقة الدخول غير مفعّلة في إعدادات Firebase.';
      default:
        return error.message?.trim().isNotEmpty == true ? error.message! : 'تعذر إكمال التحقق من الهوية.';
    }
  }

  Future<void> _forgotOldPassword() async {
    final String? message = await openForgotPassword(context, role: _role, phone: _phone.text.trim());
    if (message != null && mounted) setState(() { _notice = message; _error = null; });
  }

  Future<void> _legacyLogin() async {
    if (_phone.text.trim().isEmpty || _oldPassword.text.length < minLoginPasswordLength || _busy) {
      setState(() => _error = 'أدخل رقم الهاتف وكلمة المرور القديمة.');
      return;
    }
    setState(() { _busy = true; _error = null; _pending = null; });
    final result = await AppScope.read(context).login(role: _role, phone: _phone.text.trim(), password: _oldPassword.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isPending) {
        _pending = result.message;
      } else if (!result.isSignedIn) {
        _error = result.message;
      }
    });
  }

  Future<void> _sendRegistrationOtp() async {
    if (_busy) return;
    if (_name.text.trim().length < 2) {
      setState(() => _error = 'أدخل اسمك الكامل.');
      return;
    }
    if (_password.text.length < minNewPasswordLength) {
      setState(() => _error = 'كلمة المرور يجب أن تكون 8 أحرف على الأقل.');
      return;
    }
    if (_phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
      setState(() => _error = 'أدخل رقم هاتف صحيحاً لإرسال رمز التحقق.');
      return;
    }
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final token = await AppScope.read(context).requestRegistrationOtp(phone: _phone.text, role: _role);
      if (!mounted) return;
      if (token.isEmpty) {
        setState(() { _busy = false; _error = 'تعذر إرسال رمز التحقق. خدمة الرسائل غير مفعّلة حالياً.'; });
        return;
      }
      setState(() {
        _busy = false;
        _customerOtpToken = token;
        _otp.clear();
        _mode = _Mode.registerOtp;
        _notice = 'تم إرسال رمز التحقق إلى هاتفك.';
      });
    } on ApiException catch (error) {
      if (mounted) setState(() { _busy = false; _error = error.message; });
    } catch (_) {
      if (mounted) setState(() { _busy = false; _error = unexpectedMessage; });
    }
  }

  Future<void> _registerPhoneAccount() async {
    if (_busy) return;
    if (_name.text.trim().length < 2) {
      setState(() => _error = 'أدخل اسمك الكامل.');
      return;
    }
    if (_phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
      setState(() => _error = 'أدخل رقم هاتف صحيحاً.');
      return;
    }
    if (_password.text.length < minNewPasswordLength) {
      setState(() => _error = 'كلمة المرور يجب أن تكون 8 أحرف على الأقل.');
      return;
    }
    if (_customerOtpToken == null || _otp.text.trim().length != 6) {
      setState(() => _error = 'أرسل رمز SMS وأدخل الرمز المكوّن من 6 أرقام.');
      return;
    }
    setState(() { _busy = true; _error = null; _notice = null; });
    final AppState state = AppScope.read(context);
    final ReferralInput referral = _signedReferral ?? parseReferral(_referral.text);
    final AuthResult result;
    if (_registrationFromLogin) {
      try {
        result = await state.registerFirebase(
          idToken: await _firebase.freshIdToken(),
          role: _role,
          name: _name.text,
          phone: _phone.text,
          password: _password.text,
          otpCode: _otp.text,
          otpToken: _customerOtpToken!,
          license: _license.text,
          manualVerification: _role == 'workshop' && _license.text.trim().isEmpty,
          city: _city.text,
          specs: _spec.text,
          refCode: referral.code,
          refSignature: referral.signature,
        );
      } catch (error) {
        if (mounted) setState(() { _busy = false; _error = error is ApiException ? error.message : unexpectedMessage; });
        return;
      }
    } else {
      result = await state.register(
        role: _role,
        name: _name.text,
        phone: _phone.text,
        password: _password.text,
        otpCode: _otp.text,
        otpToken: _customerOtpToken!,
        license: _license.text,
        manualVerification: _role == 'workshop' && _license.text.trim().isEmpty,
        city: _city.text,
        specs: _spec.text,
        refCode: referral.code,
        refSignature: referral.signature,
      );
    }
    if (!mounted) return;
    if (result.isPending && _role == 'workshop') {
      _openWorkshopPendingApprovalScreen(result.message);
      return;
    }
    setState(() {
      _busy = false;
      if (result.isPending) {
        _pending = result.message;
      } else if (!result.isSignedIn) {
        _error = result.message;
      }
    });
  }

  void _openWorkshopPendingApprovalScreen(String message) {
    setState(() {
      _busy = false;
      _pending = null;
      _error = null;
      _notice = null;
    });
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => WorkshopPendingApprovalScreen(
            serverMessage: message,
          ),
        ),
      ),
    );
  }

  Future<void> _authenticate(String provider) async {
    if (_busy) return;
    if ((_mode == _Mode.register || _mode == _Mode.registerOtp) && (_role == 'workshop' || _role == 'marketer') &&
        _phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
      setState(() => _error = _role == 'workshop' ? 'رقم هاتف الورشة إلزامي، أدخل رقماً صحيحاً للتواصل معك.' : 'رقم الهاتف إلزامي لإنشاء هذا الحساب.');
      return;
    }
    if ((_mode == _Mode.register || _mode == _Mode.registerOtp) && _name.text.trim().length < 2) {
      setState(() => _error = 'أدخل اسمك الكامل.');
      return;
    }
    if ((_mode == _Mode.register || _mode == _Mode.registerOtp) && _role != 'customer' && _password.text.length < minNewPasswordLength) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 8 أحرف على الأقل.');
      return;
    }
    if ((_mode == _Mode.register || _mode == _Mode.registerOtp) && _role != 'customer' &&
        (_customerOtpToken == null || _otp.text.trim().length != 6)) {
      setState(() => _error = 'أرسل رمز التحقق وأدخله قبل إكمال التسجيل.');
      return;
    }

    setState(() { _busy = true; _error = null; _pending = null; });
    try {
      if (!_firebaseAttemptStarted) {
        if (_firebase.currentUser != null) await _firebase.signOut();
        if (provider == 'google') {
          await _firebase.signInWithGoogle();
        } else {
          await _firebase.signInWithApple();
        }
        _firebaseAttemptStarted = true;
      }

      if (_firebase.currentUser == null) {
        throw FirebaseAuthException(code: 'no-current-user');
      }
      final String idToken = await _firebase.freshIdToken();
      if (!mounted) return;
      final AppState state = AppScope.read(context);
      final AuthResult result;

      if (_mode == _Mode.register || _mode == _Mode.registerOtp || _registrationFromLogin) {
        final referral = _signedReferral ?? parseReferral(_referral.text);
        result = await state.registerFirebase(
          idToken: idToken,
          role: _role,
          name: _name.text,
          phone: (_role == 'workshop' || _role == 'customer' || _role == 'marketer') ? _phone.text : '',
          password: _password.text,
          otpCode: _otp.text,
          otpToken: _customerOtpToken ?? '',
          license: _license.text,
          manualVerification: _role == 'workshop' && _license.text.trim().isEmpty,
          city: _city.text,
          specs: _spec.text,
          refCode: referral.code,
          refSignature: referral.signature,
        );
      } else {
        final login = await state.exchangeFirebaseIdentity(idToken: idToken);
        if (login.needsRegistration) {
          if (mounted) {
            _name.text = _firebase.currentUser?.displayName ?? _name.text;
            setState(() {
              _mode = _Mode.register;
              _registrationFromLogin = true;
              _busy = false;
              _notice = 'تم التحقق من هويتك. أكمل بيانات حساب EURO من النوع المحدد.';
            });
          }
          return;
        }
        result = login;
      }

      if (!mounted) return;
      if (result.isPending && _role == 'workshop' && _mode == _Mode.registerOtp) {
        _openWorkshopPendingApprovalScreen(result.message);
        return;
      }
      setState(() {
        _busy = false;
        if (result.isPending) {
          _pending = result.message;
        } else if (!result.isSignedIn) {
          _error = result.message;
        }
      });
    } on FirebaseAuthException catch (error) {
      if (mounted) setState(() { _busy = false; _error = _firebaseError(error); });
    } catch (error) {
      if (mounted) setState(() { _busy = false; _error = error is ApiException ? error.message : unexpectedMessage; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AuthScaffold(
      onBack: _mode != _Mode.welcome ? () => _modeTo(_Mode.welcome) : null,
      footer: Text(
        'Euro Parts · قطع غيار السيارات الأوروبية',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w500),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Semantics(
            image: true,
            label: 'شعار Euro Parts',
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: p.accent.withValues(alpha: p.isDark ? 0.24 : 0.16),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: p.isDark ? 0.45 : 0.12),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'branding/icon_1024.png',
                    width: 88,
                    height: 88,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'EURO PARTS',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.primary, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.8),
          ),
          const SizedBox(height: 6),
          Text(
            _mode == _Mode.login
                ? 'أهلاً بعودتك'
                : _mode == _Mode.registerOtp
                    ? 'تحقق من رقم هاتفك'
                    : _mode == _Mode.register
                        ? 'أنشئ حسابك وابدأ الآن'
                        : 'قطع غيار سيارتك بمكان واحد',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.text, fontSize: 23, fontWeight: FontWeight.w900, height: 1.2),
          ),
          const SizedBox(height: 5),
          Text(
            _mode == _Mode.login
                ? 'سجّل الدخول للمتابعة إلى حسابك'
                : _mode == _Mode.registerOtp
                    ? 'خطوة أخيرة لتفعيل حسابك بأمان'
                    : _mode == _Mode.register
                        ? 'اختر بياناتك المناسبة لنوع الحساب'
                        : 'اختر نوع حسابك للمتابعة',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 22),
          if (_mode == _Mode.welcome) _welcome(p),
          if (_mode == _Mode.login) _login(),
          if (_mode == _Mode.register) _register(p),
          if (_mode == _Mode.registerOtp) _registrationOtp(p),
          if (_pending != null) ...[
            const SizedBox(height: 12),
            PendingApprovalCard(message: _pending!, onBack: () => _modeTo(_Mode.login)),
          ],
          if (_notice != null) ...[const SizedBox(height: 10), AuthMessage(text: _notice!, success: true)],
          if (_error != null) ...[const SizedBox(height: 10), AuthMessage(text: _error!)],
          if (_busy) ...[
            const SizedBox(height: 14),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            Text('جارٍ التحقق من الحساب...', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          ],
        ],
      ),
    );
  }

  void _selectAccountType(String role) {
    if (_busy) return;
    setState(() {
      _role = role;
      _mode = _Mode.register;
      _error = null;
      _notice = null;
      _pending = null;
    });
  }

  Widget _welcome(Palette p) {
    return AuthFormCard(
      title: 'أهلاً بك في Euro Parts',
      children: [
        _welcomeRoleCard(
          p: p,
          index: 0,
          role: 'workshop',
          icon: Icons.business_rounded,
          title: 'شركة / ورشة',
          subtitle: 'أسعار الجملة، دفتر دين، وكاش باك خاص للورشات',
        ),
        const SizedBox(height: 10),
        _welcomeRoleCard(
          p: p,
          index: 1,
          role: 'marketer',
          icon: Icons.campaign_rounded,
          title: 'مسوّق',
          subtitle: 'عمولات ومبيعات مخصصة للمسوقين المعتمدين',
        ),
        const SizedBox(height: 10),
        _welcomeRoleCard(
          p: p,
          index: 2,
          role: 'customer',
          icon: Icons.person_rounded,
          title: 'عميل',
          subtitle: 'تصفح وشراء قطع الغيار الأصلية بسهولة',
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : AppScope.read(context).startGuestSession,
            icon: Icon(Icons.storefront_outlined, size: 19, color: p.primary),
            label: Text(
              'متابعة كضيف — تصفح متجر اليورو فقط',
              style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: p.isDark ? p.glass1 : p.bg.withValues(alpha: 0.72),
              side: BorderSide(color: p.lineStrong.withValues(alpha: 0.85)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _welcomeRoleCard({
    required Palette p,
    required int index,
    required String role,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final double start = index * 0.14;
    final double end = (0.58 + index * 0.14).clamp(0.0, 1.0);
    final Animation<double> anim = CurvedAnimation(
      parent: _welcomeController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    final bool isRtl = Directionality.of(context) == TextDirection.rtl;

    return AnimatedBuilder(
      animation: anim,
      builder: (BuildContext context, Widget? child) {
        final double t = anim.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 18 * (1.0 - t)),
            child: child,
          ),
        );
      },
      child: Semantics(
        button: true,
        label: '$title، $subtitle',
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.isDark ? p.glass2 : p.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.line),
            boxShadow: p.isDark
                ? null
                : const <BoxShadow>[
                    BoxShadow(color: Color(0x0D0F172A), blurRadius: 12, offset: Offset(0, 4)),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: _busy ? null : () => _selectAccountType(role),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: p.primary.withValues(alpha: p.isDark ? 0.18 : 0.10),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(icon, size: 22, color: p.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              title,
                              style: TextStyle(
                                color: p.text,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                subtitle,
                                maxLines: 1,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 12,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                        size: 22,
                        color: p.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String get _accountTypeLabel => switch (_role) {
    'workshop' => 'شركة / ورشة',
    'marketer' => 'مسوّق',
    'customer' => 'عميل',
    _ => 'حساب',
  };

  Widget _accountTypeBadge() => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.22)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_user_outlined, size: 17, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 7),
        Text('نوع الحساب: $_accountTypeLabel',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w700, fontSize: 13)),
      ],
    ),
  );

  Widget _login() => AuthFormCard(
    title: 'أهلاً بعودتك',
    children: [
      _accountTypeBadge(),
      const SizedBox(height: 12),
      const Text('سجّل الدخول برقم الهاتف وكلمة المرور، أو باستخدام Google.', textAlign: TextAlign.center),
      const SizedBox(height: 10),
      AppTextField(controller: _phone, label: 'رقم الهاتف',
          hint: '+963 9XXXXXXXX', icon: Icons.phone_iphone_rounded,
          keyboardType: TextInputType.phone, ltr: true, radius: 14),
      const SizedBox(height: 8),
      PasswordField(controller: _oldPassword, label: 'كلمة المرور', radius: 14),
      const SizedBox(height: 10),
      PrimaryButton(label: 'تسجيل الدخول', busy: _busy, onPressed: _legacyLogin),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(onPressed: _busy ? null : _forgotOldPassword, child: const Text('نسيت كلمة المرور؟')),
      ),
      const SizedBox(height: 8),
      _socialProviders(),
      TextButton(onPressed: _busy ? null : () => _modeTo(_Mode.register),
          child: const Text('ليس لديك حساب؟ إنشاء حساب جديد')),
    ],
  );

  Widget _register(Palette p) => AuthFormCard(
    title: _registrationFromLogin ? 'إكمال إنشاء الحساب' : 'إنشاء حساب جديد',
    children: [
      _accountTypeBadge(),
      const SizedBox(height: 12),
      if (_role == 'customer') ...[
        const Text('أدخل اسمك الكامل أولاً، ثم تابع إنشاء حسابك باستخدام Google.', textAlign: TextAlign.center),
        const SizedBox(height: 14),
        AppTextField(controller: _name, label: 'اسمك الكامل', radius: 10),
        const SizedBox(height: 8),
        _socialProviders(showAlternativeDivider: false),
      ] else ...[
        const Text('أدخل بيانات الحساب ورقم الهاتف، ثم تحقق من ملكية الرقم عبر رمز SMS.', textAlign: TextAlign.center),
        const SizedBox(height: 14),
        AppTextField(controller: _name, label: 'الاسم الكامل', radius: 10),
        const SizedBox(height: 8),
        AppTextField(controller: _phone, label: 'رقم الهاتف', hint: '+963 9XXXXXXXX',
            icon: Icons.phone_iphone_rounded, keyboardType: TextInputType.phone, ltr: true, radius: 14),
        const SizedBox(height: 8),
        PasswordField(controller: _password, label: 'كلمة المرور (8 أحرف على الأقل)', radius: 10),
        if (_role == 'workshop') ...[
          const SizedBox(height: 8),
          AppTextField(controller: _license, label: 'السجل التجاري / ترخيص الورشة (اختياري)', radius: 10),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _city.text,
            decoration: const InputDecoration(labelText: 'المحافظة'),
            items: governorates.map((city) => DropdownMenuItem(value: city, child: Text(city))).toList(),
            onChanged: (value) { if (!_busy && value != null) setState(() => _city.text = value); },
          ),
          const SizedBox(height: 8),
          AppTextField(controller: _spec, label: 'اختصاص الورشة / الماركات', radius: 10),
          Text('يمكن إكمال بيانات الورشة لاحقاً بعد إرسال الطلب.', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 8),
          AppTextField(controller: _referral, label: 'كود المسوّق (اختياري)',
              readOnly: _signedReferral?.isSigned == true, ltr: true, radius: 10),
        ],
        const SizedBox(height: 14),
        PrimaryButton(label: 'متابعة إنشاء الحساب', icon: Icons.arrow_forward_rounded,
            busy: _busy, onPressed: _sendRegistrationOtp),
      ],
      TextButton(onPressed: _busy ? null : () => _modeTo(_Mode.login), child: const Text('لديك حساب؟ تسجيل الدخول')),
    ],
  );

  Widget _registrationOtp(Palette p) => AuthFormCard(
    title: 'تأكيد رقم الهاتف',
    children: [
      _accountTypeBadge(),
      const SizedBox(height: 12),
      Text('أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى ${_phone.text.trim()}.',
          textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.5)),
      const SizedBox(height: 18),
      AppTextField(controller: _otp, label: 'رمز التحقق SMS', hint: '6 أرقام',
          icon: Icons.mark_email_read_outlined, keyboardType: TextInputType.number, ltr: true, radius: 14),
      const SizedBox(height: 14),
      PrimaryButton(label: 'تأكيد وإنشاء الحساب', icon: Icons.verified_rounded,
          busy: _busy, onPressed: _registerPhoneAccount),
      TextButton.icon(onPressed: _busy ? null : _sendRegistrationOtp,
          icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة إرسال الرمز')),
      _socialProviders(),
      TextButton(onPressed: _busy ? null : () => _modeTo(_Mode.register),
          child: const Text('تعديل بيانات الحساب')),
    ],
  );

  Widget _socialProviders({bool showAlternativeDivider = true}) {
    final Color outline = Theme.of(context).dividerColor.withValues(alpha: 0.55);
    final Color surface = Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.55);
    Widget provider({required String label, required Widget icon, required VoidCallback? onTap, required bool enabled}) {
      return Tooltip(
        message: enabled ? label : '$label — قريباً',
        child: Semantics(
          button: true,
          enabled: enabled,
          label: label,
          child: Material(
            color: surface,
            shape: CircleBorder(side: BorderSide(color: outline)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 52, height: 52, child: Center(child: icon)),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        if (showAlternativeDivider) ...[
          Row(
            children: [
              Expanded(child: Divider(color: outline)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('أو', style: TextStyle(color: Palette.of(context).muted, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              Expanded(child: Divider(color: outline)),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Text('المتابعة باستخدام', style: TextStyle(color: Palette.of(context).muted, fontSize: 12)),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            provider(label: 'Google', icon: const FaIcon(FontAwesomeIcons.google, size: 21, color: Color(0xFF4285F4)),
                onTap: _busy ? null : () => _authenticate('google'), enabled: !_busy),
            const SizedBox(width: 16),
            provider(label: 'Apple', icon: const FaIcon(FontAwesomeIcons.apple, size: 25),
                onTap: null, enabled: false),
          ],
        ),
        const SizedBox(height: 6),
        Text('Apple قريباً', style: TextStyle(color: Palette.of(context).muted, fontSize: 11)),
      ],
    );
  }
}
