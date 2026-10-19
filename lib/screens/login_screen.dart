
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'register_screen.dart';
import 'home_screen.dart';
import 'forgot_password_screen.dart';
import 'verify_email_screen.dart';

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
      showMessage('Bitte E-Mail und Passwort eingeben.');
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
        showMessage('Dein Konto wurde gesperrt.');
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
      String message = 'Anmeldung fehlgeschlagen.';

      if (e.code == 'user-not-found') {
        message =
            'Kein Benutzer mit dieser E-Mail-Adresse gefunden.';
      } else if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        message = 'E-Mail-Adresse oder Passwort ist falsch.';
      } else if (e.code == 'invalid-email') {
        message = 'Die E-Mail-Adresse ist ungültig.';
      } else if (e.code == 'too-many-requests') {
        message =
            'Zu viele Anmeldeversuche. Bitte später erneut versuchen.';
      }

      showMessage(message);
    } catch (e) {
      showMessage('Fehler beim Anmelden: $e');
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
                child: const Text(
                  'DIGITALE WAHLPLATTFORM',
                  style: TextStyle(
                    color: white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Ihre Stimme.\nIhre Zukunft.',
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
              const Text(
                'Demokratie beginnt mit Ihrer Entscheidung.',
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
                  const Text(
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
              const Text(
                'Willkommen zurück',
                style: TextStyle(
                  color: white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Melden Sie sich an, um fortzufahren.',
                style: TextStyle(
                  color: muted,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 34),
              const Text(
                'E-Mail-Adresse',
                style: TextStyle(
                  color: white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 9),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(color: white),
                decoration: inputDecoration(
                  label: 'E-Mail eingeben',
                  icon: Icons.mail_outline_rounded,
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Passwort',
                style: TextStyle(
                  color: white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 9),
              TextField(
                controller: passwordController,
                obscureText: hidePassword,
                style: const TextStyle(color: white),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => login(),
                decoration: inputDecoration(
                  label: 'Passwort eingeben',
                  icon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    tooltip: hidePassword
                        ? 'Passwort anzeigen'
                        : 'Passwort verbergen',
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
                      const Text(
                        'E-Mail merken',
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
                    child: const Text(
                      'Passwort vergessen?',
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
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Einloggen',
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
                  const Flexible(
                    child: Text(
                      'Noch kein Konto?',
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
                    child: const Text(
                      'Registrieren',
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
              const Row(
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
                      'Sicherer Zugang zur WahlApp',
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
