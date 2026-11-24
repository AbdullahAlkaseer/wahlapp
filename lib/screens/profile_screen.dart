
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import 'login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const bg = Color(0xFF07152B);
  static const card = Color(0xFF102846);
  static const accent = Color(0xFF1654B1);
  static const muted = Color(0xFFB4C5DD);

  String language = 'de';
  late final Future<DocumentSnapshot<Map<String, dynamic>>> userData;

  String tr(String de, String en, String ar) {
    final code = Localizations.localeOf(context).languageCode;
    if (code == 'ar') return ar;
    return code == 'en' ? en : de;
  }

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    userData = user == null
        ? Future.error(StateError('Not signed in'))
        : FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      final saved = prefs.getString('wahlapp_language') ?? 'de';
      language = const {'de', 'en', 'ar'}.contains(saved) ? saved : 'de';
    });
  }

  Future<void> _setLanguage(String code) async {
    await MyApp.of(context)?.setLanguage(code);
    if (!mounted) return;
    setState(() => language = code);
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _detail(String title, String value) {
    return ListTile(
      title: Text(
        title,
        style: const TextStyle(color: muted, fontSize: 13),
      ),
      subtitle: Text(
        value,
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
    );
  }

  void _personalData(bool isAdmin, bool isVerified) {
    final user = FirebaseAuth.instance.currentUser;
    final yes = tr(
        'Ja',
        'Yes',
        'نعم',
      );
    final no = tr(
        'Nein',
        'No',
        'لا',
      );

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _DetailsPage(
          title: tr(
        'Persönliche Daten',
        'Personal information',
        'البيانات الشخصية',
      ),
          children: [
            _detail(tr(
        'E-Mail-Adresse',
        'Email address',
        'البريد الإلكتروني',
      ),
                user?.email ?? tr(
        'Nicht vorhanden',
        'Not available',
        'غير متوفر',
      )),
            _detail(tr(
        'E-Mail bestätigt',
        'Email verified',
        'تم تأكيد البريد الإلكتروني',
      ),
                user?.emailVerified == true ? yes : no),
            _detail(tr(
        'Identität bereits geprüft',
        'Identity checked previously',
        'تم التحقق من الهوية سابقاً',
      ),
                isVerified ? yes : no),
            if (isAdmin)
              _detail(tr(
        'Rolle',
        'Role',
        'الدور',
      ),
                  tr(
        'Administrator',
        'Administrator',
        'مسؤول',
      )),
          ],
        ),
      ),
    );
  }

  Future<void> _passwordReset() async {
    final email = FirebaseAuth.instance.currentUser?.email;

    if (email == null) {
      _message(tr(
        'Keine E-Mail-Adresse vorhanden.',
        'No email address available.',
        'لا يوجد بريد إلكتروني.',
      ));
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(
        'Passwort ändern',
        'Change password',
        'تغيير كلمة المرور',
      )),
        content: Text(tr(
        'Wir senden einen Link zum Ändern deines Passworts an $email.',
        'We will send a password reset link to $email.',
        'سنرسل رابطًا لتغيير كلمة المرور إلى $email.',
      )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(
        'Abbrechen',
        'Cancel',
        'إلغاء',
      )),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(
        'Link senden',
        'Send link',
        'إرسال الرابط',
      )),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _message(tr(
        'Falls die Adresse registriert ist, erhältst du eine E-Mail.',
        'If this address is registered, you will receive an email.',
        'إذا كان البريد الإلكتروني مسجلاً، فستصلك رسالة.',
      ));
    } on FirebaseAuthException catch (e) {
      _message(
        '${tr(
        'E-Mail konnte nicht gesendet werden',
        'Could not send email',
        'تعذر إرسال البريد الإلكتروني',
      )}: '
        '${e.message ?? e.code}',
      );
    } catch (_) {
      _message(tr(
        'E-Mail konnte nicht gesendet werden.',
        'Could not send email.',
        'تعذر إرسال البريد الإلكتروني.',
      ));
    }
  }

  void _settings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (pageContext, updatePage) => Scaffold(
            backgroundColor: bg,
            appBar: AppBar(
              title: Text(tr(
        'Sprache',
        'Language',
        'اللغة',
      )),
              backgroundColor: bg,
              foregroundColor: Colors.white,
            ),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 550),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      tr(
        'Sprache auswählen',
        'Choose language',
        'اختر اللغة',
      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          for (final entry in const [
                            ('de', 'Deutsch'),
                            ('en', 'English'),
                            ('ar', 'العربية'),
                          ])
                            RadioListTile<String>(
                              title: Text(
                                entry.$2,
                                style: const TextStyle(color: Colors.white),
                              ),
                              value: entry.$1,
                              groupValue: language,
                              activeColor: const Color(0xFF60A5FA),
                              onChanged: (value) async {
                                if (value == null || value == language) return;

                                final selectedLanguage =
                                    value == 'ar' ? 'العربية' : (value == 'en' ? 'English' : 'Deutsch');
                                final confirmed = await showDialog<bool>(
                                  context: pageContext,
                                  builder: (dialogContext) => AlertDialog(
                                    title: Text(tr(
        'Sprache ändern?',
        'Change language?',
        'هل تريد تغيير اللغة؟',
      )),
                                    content: Text(tr(
        'Möchtest du die Sprache der App auf $selectedLanguage ändern?',
        'Do you want to change the app language to $selectedLanguage?',
        'هل تريد تغيير لغة التطبيق إلى $selectedLanguage؟',
      )),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext, false),
                                        child: Text(tr(
        'Abbrechen',
        'Cancel',
        'إلغاء',
      )),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext, true),
                                        child: Text(tr(
        'Bestätigen',
        'Confirm',
        'تأكيد',
      )),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirmed != true || !pageContext.mounted) {
                                  return;
                                }
                                await _setLanguage(value);
                                if (pageContext.mounted) {
                                  updatePage(() {});
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr(
        'Deine Auswahl wird gespeichert und für die gesamte App übernommen. Noch nicht übersetzte Seiten folgen schrittweise.',
        'Your choice is saved and applied across the app. Pages not yet translated will follow step by step.',
        'سيتم حفظ اختيارك وتطبيقه على التطبيق بالكامل. ستتم ترجمة الصفحات المتبقية تدريجيًا.',
      ),
                      style: const TextStyle(color: muted),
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

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(
        'Abmelden?',
        'Log out?',
        'هل تريد تسجيل الخروج؟',
      )),
        content: Text(tr(
        'Möchtest du dich wirklich abmelden?',
        'Are you sure you want to log out?',
        'هل أنت متأكد من رغبتك في تسجيل الخروج؟',
      )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(
        'Abbrechen',
        'Cancel',
        'إلغاء',
      )),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(
        'Abmelden',
        'Log out',
        'تسجيل الخروج',
      )),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await FirebaseAuth.instance.signOut();
      // Beim Abmelden die App-Sprache auf Deutsch zurücksetzen.
      if (!mounted) return;
      await MyApp.of(context)?.setLanguage('de');
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (_) {
      _message(tr(
        'Abmelden fehlgeschlagen.',
        'Failed to log out.',
        'فشل تسجيل الخروج.',
      ));
    }
  }

  Widget _statusTile(
    IconData icon,
    String title,
    bool verified,
    Color color,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 17),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF08376A), Color(0xFF061E3D)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: const Color(0xFF14549B)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 27),
            ),
            const SizedBox(height: 11),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 17,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: verified
                    ? const Color(0xFF148A49)
                    : const Color(0xFF8B4922),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                verified ? tr(
        'Ja',
        'Yes',
        'نعم',
      ) : tr(
        'Nein',
        'No',
        'لا',
      ),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuItem(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: const Color(0xFF10233F),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 15,
              vertical: 12,
            ),
            child: Row(
              children: [
                const SizedBox(width: 0),
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFF133F78),
                  child: Icon(icon, color: Colors.white, size: 23),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(tr(
        'Mein Profil',
        'My Profile',
        'ملفي الشخصي',
      )),
        backgroundColor: bg,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: userData,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                tr(
        'Profil konnte nicht geladen werden.',
        'Could not load profile.',
        'تعذر تحميل الملف الشخصي.',
      ),
                style: const TextStyle(color: Colors.white),
              ),
            );
          }

          final data = snapshot.data?.data() ?? {};
          final verified = data['isVerified'] == true;
          final admin = data['isAdmin'] == true;
          final emailVerified = user?.emailVerified == true;
          final secure = verified && emailVerified;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(17, 8, 17, 24),
                children: [
                  Container(
                    height: 194,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      image: const DecorationImage(
                        image: AssetImage(
                          'assets/images/reichstag_nacht.png',
                        ),
                        fit: BoxFit.cover,
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x9903142B),
                            Color(0xCC03142B),
                          ],
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircleAvatar(
                            radius: 33,
                            backgroundColor: accent,
                            child: Icon(
                              Icons.person,
                              color: Colors.white,
                              size: 39,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            child: Text(
                              user?.email ??
                                  tr(
        'Kein Benutzer',
        'No user',
        'لا يوجد مستخدم',
      ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xBB134371),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.circle,
                                  size: 9,
                                  color: Color(0xFF32D477),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tr(
        'Aktives Konto',
        'Active account',
        'حساب نشط',
      ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _statusTile(
                        Icons.mark_email_read_outlined,
                        tr(
        'E-Mail bestätigt',
        'Email verified',
        'تم تأكيد البريد الإلكتروني',
      ),
                        emailVerified,
                        const Color(0xFF60A5FA),
                      ),
                      const SizedBox(width: 12),
                      _statusTile(
                        Icons.verified_user_outlined,
                        tr(
        'Identität bereits geprüft',
        'Identity checked previously',
        'تم التحقق من الهوية سابقاً',
      ),
                        verified,
                        const Color(0xFF32D477),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: const Color(0xFF083363),
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(
                        color: const Color(0xFF155B9D),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          secure ? Icons.shield : Icons.info_outline,
                          color: secure
                              ? const Color(0xFF38D98D)
                              : Colors.orangeAccent,
                          size: 34,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                secure
                                    ? tr(
        'Kontobestätigungen vorhanden',
        'Account checks recorded',
        'تم تسجيل فحوص الحساب',
      )
                                    : tr(
        'Bestätigung noch offen',
        'Verification pending',
        'التحقق لم يكتمل بعد',
      ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                secure
                                    ? tr(
        'Die Wahlfreigabe ist separat und nur 20 Minuten gültig.',
        'Voting authorization is separate and valid for only 20 minutes.',
        'صلاحية التصويت منفصلة ومدتها 20 دقيقة فقط.',
      )
                                    : tr(
        'Bitte schließe die erforderlichen Bestätigungen ab.',
        'Please complete the required verifications.',
        'يرجى إكمال خطوات التحقق المطلوبة.',
      ),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    tr(
        'Profiloptionen',
        'Profile options',
        'خيارات الملف الشخصي',
      ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _menuItem(
                    Icons.person_outline,
                    tr(
        'Persönliche Daten',
        'Personal information',
        'البيانات الشخصية',
      ),
                    tr(
        'Deine Kontodaten ansehen',
        'View your account details',
        'عرض بيانات حسابك',
      ),
                    () => _personalData(admin, verified),
                  ),
                  _menuItem(
                    Icons.lock_outline,
                    tr(
        'Passwort ändern',
        'Change password',
        'تغيير كلمة المرور',
      ),
                    tr(
        'Passwort sicher verwalten',
        'Manage your password securely',
        'إدارة كلمة المرور بأمان',
      ),
                    _passwordReset,
                  ),
                  _menuItem(
                    Icons.language,
                    tr(
        'Sprache',
        'Language',
        'اللغة',
      ),
                    tr(
        'Deutsch, Englisch oder Arabisch',
        'German, English or Arabic',
        'الألمانية أو الإنجليزية أو العربية',
      ),
                    _settings,
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE62B50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _logout,
                      icon: const Icon(Icons.logout),
                      label: Text(
                        tr(
        'Abmelden',
        'Log out',
        'تسجيل الخروج',
      ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DetailsPage extends StatelessWidget {
  const _DetailsPage({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07152B),
      appBar: AppBar(
        title: Text(title),
        backgroundColor: const Color(0xFF07152B),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF102846),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(children: children),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
