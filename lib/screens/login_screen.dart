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
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool rememberEmail = false;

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

  Future<void> login() async {
    try {
      // Mit E-Mail und Passwort anmelden
      final credential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      final user = credential.user;

      if (user == null) return;

      // Aktuellen Firebase-Status neu laden
      await user.reload();

      final updatedUser = FirebaseAuth.instance.currentUser;

      if (updatedUser == null) return;

      // ==========================================
      // E-MAIL-VERIFIZIERUNG PRÜFEN
      // ==========================================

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

      // ==========================================
      // FIRESTORE-BENUTZER LADEN
      // ==========================================

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(updatedUser.uid)
          .get();

      final userData = userDoc.data();

      // ==========================================
      // GESPERRTES KONTO PRÜFEN
      // ==========================================

      if (userData?['blocked'] == true) {
        await FirebaseAuth.instance.signOut();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Dein Konto wurde gesperrt.',
            ),
          ),
        );

        return;
      }

      // WICHTIG:
      // Keine Admin-Freigabe wird hier geprüft.
      //
      // isVerified wird hier ebenfalls NICHT geprüft,
      // weil dieses Feld für eure spätere
      // Identitätsverifizierung verwendet wird.

      await saveEmail();

      if (!mounted) return;

      // Erfolgreich eingeloggt
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => const HomeScreen(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message = 'Anmeldung fehlgeschlagen.';

      if (e.code == 'user-not-found') {
        message =
            'Kein Benutzer mit dieser E-Mail-Adresse gefunden.';
      } else if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        message =
            'E-Mail-Adresse oder Passwort ist falsch.';
      } else if (e.code == 'invalid-email') {
        message =
            'Die E-Mail-Adresse ist ungültig.';
      } else if (e.code == 'too-many-requests') {
        message =
            'Zu viele Anmeldeversuche. Bitte später erneut versuchen.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fehler beim Anmelden: $e',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: const Text('Einloggen'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 600,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const SizedBox(height: 30),

                const Icon(
                  Icons.lock,
                  size: 80,
                  color: Color(0xFF0D47A1),
                ),

                const SizedBox(height: 25),

                TextField(
                  controller: emailController,
                  keyboardType:
                      TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-Mail',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email),
                  ),
                ),

                const SizedBox(height: 15),

                TextField(
                  controller: passwordController,
                  decoration: const InputDecoration(
                    labelText: 'Passwort',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.lock),
                  ),
                  obscureText: true,
                  textInputAction:
                      TextInputAction.done,
                  onSubmitted: (_) {
                    login();
                  },
                ),

                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'E-Mail-Adresse merken',
                  ),
                  value: rememberEmail,
                  controlAffinity:
                      ListTileControlAffinity.leading,
                  onChanged: (value) {
                    setState(() {
                      rememberEmail =
                          value ?? false;
                    });
                  },
                ),

                const SizedBox(height: 10),

                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style:
                        ElevatedButton.styleFrom(
                      backgroundColor:
                          const Color(0xFF0D47A1),
                      foregroundColor:
                          Colors.white,
                    ),
                    onPressed: login,
                    child:
                        const Text('Einloggen'),
                  ),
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
                    'Noch kein Konto? Registrieren',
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