
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'register_screen.dart';
import 'home_screen.dart';
import 'forgot_password_screen.dart';
import 'verify_email_screen.dart';
import '../main.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const Color background = Color(0xFF071326);
  static const Color panel = Color(0xFF14233C);
  static const Color border = Color(0xFF304361);
  static const Color blue = Color(0xFF1976FF);
  static const Color accent = Color(0xFF60A5FA);
  static const Color white = Color(0xFFF5F7FC);
  static const Color muted = Color(0xFFABBAD0);

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool rememberEmail = false;
  bool hidePassword = true;
  bool isLoggingIn = false;

  String t(String de, String en, String ar) {
    final code = Localizations.localeOf(context).languageCode;
    if (code == 'ar') return ar;
    return code == 'en' ? en : de;
  }

  Future<void> changeLoginLanguage(String code) async {
    if (Localizations.localeOf(context).languageCode == code) return;
    await MyApp.of(context)?.setLanguage(code);
    if (mounted) setState(() {});
  }

  Widget buildLanguageSelector() {
    final current = Localizations.localeOf(context).languageCode;
    return Align(
      alignment: Alignment.centerRight,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PopupMenuButton<String>(
        tooltip: t('Sprache auswählen', 'Choose language', 'اختر اللغة'),
        initialValue: ['de', 'en', 'ar'].contains(current) ? current : 'de',
        onSelected: changeLoginLanguage,
        color: panel,
        itemBuilder: (_) => const [
          PopupMenuItem<String>(
            value: 'de',
            child: Text('🇩🇪 Deutsch', style: TextStyle(color: white)),
          ),
          PopupMenuItem<String>(
            value: 'en',
            child: Text('🇬🇧 English', style: TextStyle(color: white)),
          ),
          PopupMenuItem<String>(
            value: 'ar',
            child: Text('🇸🇦 العربية', style: TextStyle(color: white)),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: panel,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.language, color: accent, size: 19),
              const SizedBox(width: 8),
              Text(current == 'ar' ? '🇸🇦 العربية' : (current == 'en' ? '🇬🇧 English' : '🇩🇪 Deutsch'),
                  style: const TextStyle(color: white, fontWeight: FontWeight.w600)),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down, color: muted, size: 19),
            ],
          ),
        ),
      ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    loadSavedEmail();
  }

  Future<void> loadSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = prefs.getString('saved_email');

    if (savedEmail != null && savedEmail.isNotEmpty) {
      emailController.text = savedEmail;

      if (mounted) {
        setState(() {
          rememberEmail = true;
        });
      }
    }
  }

  Future<void> saveEmail() async {
    final prefs = await SharedPreferences.getInstance();

    if (rememberEmail) {
      await prefs.setString(
        'saved_email',
        emailController.text.trim(),
      );
    } else {
      await prefs.remove('saved_email');
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: panel,
      ),
    );
  }

  Future<void> login() async {
    if (isLoggingIn) return;

    if (emailController.text.trim().isEmpty ||
        passwordController.text.isEmpty) {
      showMessage(t('Bitte E-Mail und Passwort eingeben.', 'Please enter your email and password.', 'يرجى إدخال البريد الإلكتروني وكلمة المرور.'));
      return;
    }

    setState(() {
      isLoggingIn = true;
    });

    try {
      final credential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      final user = credential.user;
      if (user == null) return;

      await user.reload();

      final updatedUser = FirebaseAuth.instance.currentUser;
      if (updatedUser == null) return;

      // E-Mail-Verifizierung bleibt erhalten.
      if (!updatedUser.emailVerified) {
        if (!mounted) return;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => const VerifyEmailScreen(),
          ),
        );
        return;
      }

      // Firestore-Benutzerdaten laden.
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(updatedUser.uid)
          .get();

      final userData = userDoc.data();

      // Gesperrte Konten dürfen sich nicht anmelden.
      if (userData?['blocked'] == true) {
        await FirebaseAuth.instance.signOut();
        showMessage(t('Dein Konto wurde gesperrt.', 'Your account has been blocked.', 'تم حظر حسابك.'));
        return;
      }

      // isVerified wird absichtlich nicht geprüft.
      // Dieses Feld ist für die Identitätsprüfung gedacht.

      await saveEmail();

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => const HomeScreen(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      String message = t('Anmeldung fehlgeschlagen.', 'Sign-in failed.', 'فشل تسجيل الدخول.');

      if (e.code == 'user-not-found') {
        message =
            t('Kein Benutzer mit dieser E-Mail-Adresse gefunden.', 'No account found with this email address.', 'لم يتم العثور على حساب بهذا البريد الإلكتروني.');
      } else if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        message = t('E-Mail-Adresse oder Passwort ist falsch.', 'Incorrect email address or password.', 'البريد الإلكتروني أو كلمة المرور غير صحيحة.');
      } else if (e.code == 'invalid-email') {
        message = t('Die E-Mail-Adresse ist ungültig.', 'The email address is invalid.', 'عنوان البريد الإلكتروني غير صالح.');
      } else if (e.code == 'too-many-requests') {
        message =
            t('Zu viele Anmeldeversuche. Bitte später erneut versuchen.', 'Too many sign-in attempts. Please try again later.', 'محاولات تسجيل دخول كثيرة جدًا. يرجى المحاولة لاحقًا.');
      }

      showMessage(message);
    } catch (e) {
      showMessage(t('Fehler beim Anmelden: $e', 'Sign-in error: $e', 'خطأ أثناء تسجيل الدخول: $e'));
    } finally {
      if (mounted) {
        setState(() {
          isLoggingIn = false;
        });
      }
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  InputDecoration inputDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: muted),
      prefixIcon: Icon(icon, color: accent),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFF0D1B30),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 19,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: accent,
          width: 1.5,
        ),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    );
  }

  Widget buildImagePanel() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/images/reichstag_nacht.png',
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              color: const Color(0xFF10213B),
              child: const Center(
                child: Icon(
                  Icons.account_balance_rounded,
                  size: 110,
                  color: accent,
                ),
              ),
            );
          },
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x33071326),
                Color(0x88071326),
                Color(0xFF071326),
              ],
              stops: [0.0, 0.52, 1.0],
            ),
          ),
        ),
        Positioned(
          left: 40,
          right: 30,
          bottom: 58,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: blue.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.40),
                  ),
                ),
                child: Text(
                  t('DIGITALE WAHLPLATTFORM', 'DIGITAL VOTING PLATFORM', 'منصة التصويت الرقمية'),
                  style: TextStyle(
                    color: white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                t('Ihre Stimme.\nIhre Zukunft.', 'Your vote.\nYour future.', 'صوتك.\nمستقبلك.'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 44,
                  fontWeight: FontWeight.w800,
                  height: 1.13,
                  letterSpacing: -1.2,
                  shadows: [
                    Shadow(
                      color: Color(0x99000000),
                      blurRadius: 18,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 15),
              Text(
                t('Demokratie beginnt mit Ihrer Entscheidung.', 'Democracy begins with your decision.', 'تبدأ الديمقراطية بقرارك.'),
                style: TextStyle(
                  color: Color(0xFFE2EAF6),
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget buildLoginForm() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: 26,
          vertical: 35,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildLanguageSelector(),
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 49,
                    height: 49,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [blue, accent],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.how_to_vote_rounded,
                      color: Colors.white,
                      size: 27,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'WahlApp',
                    style: TextStyle(
                      color: white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 43),
              Text(
                t('Willkommen zurück', 'Welcome back', 'مرحبًا بعودتك'),
                style: TextStyle(
                  color: white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t('Melden Sie sich an, um fortzufahren.', 'Sign in to continue.', 'سجّل الدخول للمتابعة.'),
                style: TextStyle(
                  color: muted,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 34),
              Text(
                t('E-Mail-Adresse', 'Email address', 'البريد الإلكتروني'),
                style: TextStyle(
                  color: white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 9),
              TextField(
                controller: emailController,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(color: white),
                decoration: inputDecoration(
                  label: t('E-Mail eingeben', 'Enter your email', 'أدخل بريدك الإلكتروني'),
                  icon: Icons.mail_outline_rounded,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                t('Passwort', 'Password', 'كلمة المرور'),
                style: TextStyle(
                  color: white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 9),
              TextField(
                controller: passwordController,
                textDirection: TextDirection.ltr,
                obscureText: hidePassword,
                style: const TextStyle(color: white),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => login(),
                decoration: inputDecoration(
                  label: t('Passwort eingeben', 'Enter your password', 'أدخل كلمة المرور'),
                  icon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    tooltip: hidePassword
                        ? t('Passwort anzeigen', 'Show password', 'إظهار كلمة المرور')
                        : t('Passwort verbergen', 'Hide password', 'إخفاء كلمة المرور'),
                    icon: Icon(
                      hidePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: muted,
                    ),
                    onPressed: () {
                      setState(() {
                        hidePassword = !hidePassword;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: rememberEmail,
                        activeColor: blue,
                        checkColor: Colors.white,
                        side: const BorderSide(color: muted),
                        onChanged: (value) {
                          setState(() {
                            rememberEmail = value ?? false;
                          });
                        },
                      ),
                      Text(
                        t('E-Mail merken', 'Remember email', 'تذكّر البريد الإلكتروني'),
                        style: TextStyle(
                          color: muted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              const ForgotPasswordScreen(),
                        ),
                      );
                    },
                    child: Text(
                      t('Passwort vergessen?', 'Forgot password?', 'هل نسيت كلمة المرور؟'),
                      style: TextStyle(color: accent),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: isLoggingIn ? null : login,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: border,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: isLoggingIn
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              t('Einloggen', 'Sign in', 'تسجيل الدخول'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(width: 10),
                            Icon(Icons.arrow_forward_rounded),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      t('Noch kein Konto?', 'Don’t have an account?', 'ليس لديك حساب؟'),
                      style: TextStyle(color: muted),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              const RegisterScreen(),
                        ),
                      );
                    },
                    child: Text(
                      t('Registrieren', 'Register', 'إنشاء حساب'),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 35),
              const Divider(color: border),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    color: accent,
                    size: 17,
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      t('Sicherer Zugang zur WahlApp', 'Secure access to WahlApp', 'دخول آمن إلى WahlApp'),
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 850;

          if (wide) {
            return Row(
              textDirection: TextDirection.ltr,
              children: [
                Expanded(
                  flex: 11,
                  child: buildImagePanel(),
                ),
                Expanded(
                  flex: 10,
                  child: buildLoginForm(),
                ),
              ],
            );
          }

          return Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/reichstag_nacht.png',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return const ColoredBox(
                      color: background,
                    );
                  },
                ),
              ),
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xDD071326),
                        Color(0xF5071326),
                      ],
                    ),
                  ),
                ),
              ),
              buildLoginForm(),
            ],
          );
        },
      ),
    );
  }
}
