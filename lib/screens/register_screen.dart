
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../theme/app_theme.dart';
import 'verify_email_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  String tr(String de, String en, String ar) {
    final code = Localizations.localeOf(context).languageCode;
    if (code == 'ar') return ar;
    return code == 'en' ? en : de;
  }

  bool passwordVisible = false;
  bool isLoading = false;

  Future<void> register() async {
    if (isLoading) return;

    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Bitte E-Mail-Adresse und Passwort eingeben.', 'Please enter your email address and password.', 'يرجى إدخال البريد الإلكتروني وكلمة المرور.')),
        ),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final credential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        throw Exception(tr('Benutzer konnte nicht erstellt werden.', 'Could not create user.', 'تعذّر إنشاء الحساب.'));
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
        'email': user.email,
        'hasVoted': false,
        'blocked': false,
        'isAdmin': false,
        'isVerified': false,
      });

      await user.sendEmailVerification();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Registrierung erfolgreich. Bitte bestätigen Sie Ihre E-Mail-Adresse.', 'Registration successful. Please verify your email address.', 'تم التسجيل بنجاح. يُرجى تأكيد عنوان بريدك الإلكتروني.'),
          ),
        ),
      );

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const VerifyEmailScreen(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message = tr('Registrierung fehlgeschlagen.', 'Registration failed.', 'فشل التسجيل.');

      if (e.code == 'email-already-in-use') {
        message = tr('Für diese E-Mail-Adresse existiert bereits ein Konto.', 'An account with this email address already exists.', 'يوجد حساب مسجّل بهذا البريد الإلكتروني بالفعل.');
      } else if (e.code == 'invalid-email') {
        message = tr('Die E-Mail-Adresse ist ungültig.', 'The email address is invalid.', 'عنوان البريد الإلكتروني غير صالح.');
      } else if (e.code == 'weak-password') {
        message = tr('Das Passwort ist zu schwach.', 'The password is too weak.', 'كلمة المرور ضعيفة جدًا.');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${tr('Fehler bei der Registrierung', 'Registration error', 'خطأ أثناء التسجيل')}: $e"),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Widget buildRegisterCard() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 450),
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: AppTheme.surface.withOpacity(0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(19),
              ),
              child: const Icon(
                Icons.person_add_alt_1_outlined,
                color: AppTheme.accent,
                size: 35,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              tr('Konto erstellen', 'Create account', 'إنشاء حساب'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.text,
                fontSize: 27,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              tr('Registrieren Sie sich bei WahlApp.', 'Sign up for WahlApp.', 'سجّل في تطبيق WahlApp.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.muted,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            tr('E-Mail-Adresse', 'Email address', 'البريد الإلكتروني'),
            style: TextStyle(
              color: AppTheme.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              hintText: tr('name@beispiel.de', 'name@example.com', 'name@example.com'),
              prefixIcon: Icon(Icons.mail_outline),
            ),
            ),
          ),
          const SizedBox(height: 21),
          Text(
            tr('Passwort', 'Password', 'كلمة المرور'),
            style: TextStyle(
              color: AppTheme.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: passwordController,
            obscureText: !passwordVisible,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => register(),
            decoration: InputDecoration(
              hintText: tr('Passwort erstellen', 'Create password', 'أنشئ كلمة مرور'),
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: passwordVisible
                    ? tr('Passwort verbergen', 'Hide password', 'إخفاء كلمة المرور')
                    : tr('Passwort anzeigen', 'Show password', 'إظهار كلمة المرور'),
                onPressed: () {
                  setState(() {
                    passwordVisible = !passwordVisible;
                  });
                },
                icon: Icon(
                  passwordVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            tr('Verwenden Sie ein sicheres Passwort mit mindestens 6 Zeichen.', 'Use a secure password with at least 6 characters.', 'استخدم كلمة مرور آمنة تتكون من 6 أحرف على الأقل.'),
            style: TextStyle(
              color: AppTheme.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: isLoading ? null : register,
              child: isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('Konto erstellen', 'Create account', 'إنشاء حساب'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.arrow_forward, size: 19),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 23),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  tr('Bereits ein Konto?', 'Already have an account?', 'هل لديك حساب بالفعل؟'),
                  style: TextStyle(color: AppTheme.muted),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('Jetzt anmelden', 'Log in now', 'تسجيل الدخول الآن')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildDesktopIntroduction() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 510),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 15,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight.withOpacity(0.9),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.shield_outlined,
                  color: AppTheme.accent,
                  size: 18,
                ),
                SizedBox(width: 8),
                Text(
                  'WAHLAPP',
                  style: TextStyle(
                    color: AppTheme.accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 35),
          Text(
            tr('Ihre Stimme.\nIhre Zukunft.', 'Your vote.\nYour future.', 'صوتك.\nمستقبلك.'),
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 49,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            tr('Erstellen Sie Ihr persönliches Konto und werden Sie Teil unserer digitalen Wahlplattform.', 'Create your personal account and become part of our digital voting platform.', 'أنشئ حسابك الشخصي وكن جزءًا من منصتنا الرقمية للتصويت.'),
            style: TextStyle(
              color: AppTheme.muted,
              fontSize: 18,
              height: 1.65,
            ),
          ),
          const SizedBox(height: 34),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface.withOpacity(0.85),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  color: AppTheme.accent,
                  size: 28,
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    tr('Registrieren, E-Mail-Adresse bestätigen und anschließend die Identität verifizieren.', 'Register, verify your email address, and then verify your identity.', 'سجّل حسابًا، وأكّد بريدك الإلكتروني، ثم تحقّق من هويتك.'),
                    style: TextStyle(
                      color: AppTheme.text,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/reichstag_nacht.png',
            fit: BoxFit.cover,
            alignment: Alignment.bottomCenter,
            errorBuilder: (context, error, stackTrace) {
              return const ColoredBox(
                color: Color(0xFF071326),
              );
            },
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF071326).withOpacity(0.86),
                  const Color(0xFF071326).withOpacity(0.72),
                  const Color(0xFF071326).withOpacity(0.60),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isDesktop = constraints.maxWidth >= 1050;

                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: isDesktop ? 45 : 20,
                          vertical: 30,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 1150,
                          ),
                          child: isDesktop
                              ? Row(
                                  children: [
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 55,
                                        ),
                                        child: buildDesktopIntroduction(),
                                      ),
                                    ),
                                    Expanded(
                                      child: Center(
                                        child: buildRegisterCard(),
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 450,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Row(
                                            children: [
                                              Icon(
                                                Icons.shield_outlined,
                                                color: AppTheme.accent,
                                                size: 25,
                                              ),
                                              SizedBox(width: 10),
                                              Text(
                                                'WahlApp',
                                                style: TextStyle(
                                                  color: AppTheme.text,
                                                  fontSize: 23,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 22),
                                          Text(
                                            tr('Ihre Stimme.\nIhre Zukunft.', 'Your vote.\nYour future.', 'صوتك.\nمستقبلك.'),
                                            style: TextStyle(
                                              color: AppTheme.text,
                                              fontSize: 32,
                                              height: 1.15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            tr('Erstellen Sie Ihr Konto und starten Sie mit WahlApp.', 'Create your account and get started with WahlApp.', 'أنشئ حسابك وابدأ باستخدام WahlApp.'),
                                            style: TextStyle(
                                              color: AppTheme.muted,
                                              fontSize: 14,
                                              height: 1.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    buildRegisterCard(),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
