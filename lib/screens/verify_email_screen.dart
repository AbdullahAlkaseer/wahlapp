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

  @override
  void initState() {
    super.initState();

    // Alle 2 Sekunden automatisch prüfen,
    // ob die E-Mail bestätigt wurde.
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

      if (user == null) {
        isChecking = false;
        return;
      }

      // Neuesten Status von Firebase holen
      await user.reload();

      final updatedUser = FirebaseAuth.instance.currentUser;

      if (updatedUser != null && updatedUser.emailVerified) {
        timer?.cancel();

        // Nach erfolgreicher Bestätigung ausloggen,
        // damit der Benutzer sich normal anmelden kann.
        await FirebaseAuth.instance.signOut();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'E-Mail erfolgreich bestätigt ✅',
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
      debugPrint(
        'Fehler beim Prüfen der E-Mail-Bestätigung: $e',
      );
    } finally {
      isChecking = false;
    }
  }

  Future<void> sendVerificationEmail() async {
    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) return;

      await user.sendEmailVerification();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bestätigungs-E-Mail wurde erneut gesendet.',
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message =
          'Bestätigungs-E-Mail konnte nicht gesendet werden.';

      if (e.code == 'too-many-requests') {
        message =
            'Zu viele Versuche. Bitte warte einen Moment.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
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
        title: const Text('E-Mail bestätigen'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: logout,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 600,
          ),
          child: Padding(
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

                const Text(
                  'Bestätige deine E-Mail-Adresse',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  user?.email ?? '',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 25),

                const CircularProgressIndicator(),

                const SizedBox(height: 20),

                const Text(
                  'Wir warten auf deine Bestätigung.\n'
                  'Sobald du den Link in der E-Mail bestätigst, '
                  'wirst du automatisch zum Login weitergeleitet.',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 30),

                OutlinedButton.icon(
                  onPressed: sendVerificationEmail,
                  icon: const Icon(Icons.refresh),
                  label: const Text(
                    'Bestätigungs-E-Mail erneut senden',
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