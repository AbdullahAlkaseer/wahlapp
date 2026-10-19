import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'login_screen.dart';

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? timer;
  bool isChecking = false;
  bool isSending = false;

  String tr(String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  @override
  void initState() {
    super.initState();

    timer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => checkVerification(),
    );
  }

  Future<void> checkVerification() async {
    if (isChecking) return;

    isChecking = true;

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) return;

      await user.reload();

      final updatedUser = FirebaseAuth.instance.currentUser;

      if (updatedUser != null && updatedUser.emailVerified) {
        timer?.cancel();

        await FirebaseAuth.instance.signOut();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'E-Mail erfolgreich bestätigt ✅',
                'Email successfully verified ✅',
                'تم تأكيد البريد الإلكتروني بنجاح ✅',
              ),
            ),
          ),
        );

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => const LoginScreen(),
          ),
          (route) => false,
        );
      }
    } catch (e) {
      debugPrint('Email verification check failed: $e');
    } finally {
      isChecking = false;
    }
  }

  Future<void> sendVerificationEmail() async {
    if (isSending) return;

    setState(() => isSending = true);

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) return;

      await user.sendEmailVerification();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Bestätigungs-E-Mail wurde erneut gesendet.',
              'Verification email has been sent again.',
              'تم إرسال رسالة تأكيد البريد الإلكتروني مرة أخرى.',
            ),
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message = tr(
        'Bestätigungs-E-Mail konnte nicht gesendet werden.',
        'Could not send verification email.',
        'تعذّر إرسال رسالة تأكيد البريد الإلكتروني.',
      );

      if (e.code == 'too-many-requests') {
        message = tr(
          'Zu viele Versuche. Bitte warte einen Moment.',
          'Too many attempts. Please wait a moment.',
          'محاولات كثيرة جدًا. يُرجى الانتظار قليلًا.',
        );
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) {
        setState(() => isSending = false);
      }
    }
  }

  Future<void> logout() async {
    timer?.cancel();

    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const LoginScreen(),
      ),
      (route) => false,
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: Text(
          tr('E-Mail bestätigen', 'Verify email', 'تأكيد البريد الإلكتروني'),
        ),
        actions: [
          IconButton(
            tooltip: tr('Abmelden', 'Log out', 'تسجيل الخروج'),
            icon: const Icon(Icons.logout),
            onPressed: logout,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.mark_email_unread,
                  size: 100,
                  color: Color(0xFF0D47A1),
                ),
                const SizedBox(height: 20),
                Text(
                  tr(
                    'Bestätige deine E-Mail-Adresse',
                    'Verify your email address',
                    'أكّد عنوان بريدك الإلكتروني',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  user?.email ?? '',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                ),
                const SizedBox(height: 25),
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                Text(
                  tr(
                    'Wir warten auf deine Bestätigung.\n'
                    'Sobald du den Link in der E-Mail bestätigst, '
                    'wirst du automatisch zum Login weitergeleitet.',
                    'We are waiting for your confirmation.\n'
                    'Once you verify your email using the link, '
                    'you will automatically be redirected to login.',
                    'ننتظر تأكيد بريدك الإلكتروني.\n'
                    'بمجرد الضغط على رابط التأكيد في رسالة البريد الإلكتروني، '
                    'سيتم توجيهك تلقائيًا إلى صفحة تسجيل الدخول.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 30),
                OutlinedButton.icon(
                  onPressed: isSending ? null : sendVerificationEmail,
                  icon: isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.refresh),
                  label: Text(
                    tr(
                      'Bestätigungs-E-Mail erneut senden',
                      'Resend verification email',
                      'إعادة إرسال رسالة التأكيد',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
