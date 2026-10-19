import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final TextEditingController emailController = TextEditingController();

  bool isLoading = false;

  String tr(String de, String en, String ar) {
    switch (Localizations.localeOf(context).languageCode) {
      case 'en':
        return en;
      case 'ar':
        return ar;
      default:
        return de;
    }
  }

  Future<void> resetPassword() async {
    if (isLoading) return;

    final email = emailController.text.trim();

    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(
            'Bitte gib deine E-Mail-Adresse ein.',
            'Please enter your email address.',
            'يرجى إدخال عنوان بريدك الإلكتروني.',
          )),
        ),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(
            'E-Mail zum Zurücksetzen wurde gesendet.',
            'Password reset email has been sent.',
            'تم إرسال رسالة إعادة تعيين كلمة المرور.',
          )),
        ),
      );

      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message = tr(
        'Passwort konnte nicht zurückgesetzt werden.',
        'Could not reset password.',
        'تعذرت إعادة تعيين كلمة المرور.',
      );

      if (e.code == 'invalid-email') {
        message = tr(
          'Die E-Mail-Adresse ist ungültig.',
          'The email address is invalid.',
          'عنوان البريد الإلكتروني غير صالح.',
        );
      } else if (e.code == 'too-many-requests') {
        message = tr(
          'Zu viele Versuche. Bitte versuche es später erneut.',
          'Too many attempts. Please try again later.',
          'عدد المحاولات كبير جدًا. يرجى المحاولة لاحقًا.',
        );
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(
            'Ein unerwarteter Fehler ist aufgetreten.',
            'An unexpected error occurred.',
            'حدث خطأ غير متوقع.',
          )),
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(
          'Passwort vergessen',
          'Forgot password',
          'نسيت كلمة المرور',
        )),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.lock_reset_rounded,
                  size: 65,
                  color: Color(0xFF60A5FA),
                ),
                const SizedBox(height: 25),
                Text(
                  tr(
                    'Passwort zurücksetzen',
                    'Reset your password',
                    'إعادة تعيين كلمة المرور',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  tr(
                    'Bitte gib deine E-Mail-Adresse ein. '
                    'Wir senden dir einen Link zum Zurücksetzen '
                    'deines Passworts.',
                    'Please enter your email address. '
                    'We will send you a link to reset '
                    'your password.',
                    'يرجى إدخال عنوان بريدك الإلكتروني. '
                    'سنرسل إليك رابطًا لإعادة تعيين كلمة المرور.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 30),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textDirection: TextDirection.ltr,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => resetPassword(),
                  decoration: InputDecoration(
                    labelText: tr(
                      'E-Mail-Adresse',
                      'Email address',
                      'عنوان البريد الإلكتروني',
                    ),
                    prefixIcon: const Icon(Icons.mail_outline_rounded),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 25),
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: isLoading ? null : resetPassword,
                    icon: isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(tr(
                      'Link senden',
                      'Send reset link',
                      'إرسال رابط إعادة التعيين',
                    )),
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
