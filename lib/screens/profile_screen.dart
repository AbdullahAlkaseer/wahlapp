import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    userData = user == null
        ? Future.error(StateError('Nicht angemeldet'))
        : FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => language = prefs.getString('wahlapp_language') ?? 'de');
  }

  Future<void> _setLanguage(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wahlapp_language', code);
    if (mounted) setState(() => language = code);
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _personalData(bool isAdmin, bool isVerified) {
    final user = FirebaseAuth.instance.currentUser;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _DetailsPage(
      title: 'Persönliche Daten',
      children: [
        _detail('E-Mail-Adresse', user?.email ?? 'Nicht vorhanden'),
        _detail('E-Mail bestätigt', user?.emailVerified == true ? 'Ja' : 'Nein'),
        _detail('Identität bestätigt', isVerified ? 'Ja' : 'Nein'),
        if (isAdmin) _detail('Rolle', 'Administrator'),
      ],
    )));
  }

  Widget _detail(String name, String value) => ListTile(
    title: Text(name, style: const TextStyle(color: muted, fontSize: 13)),
    subtitle: Text(value, style: const TextStyle(color: Colors.white, fontSize: 16)),
  );

  Future<void> _passwordReset() async {
    final email = FirebaseAuth.instance.currentUser?.email;
    if (email == null) {
      _message('Keine E-Mail-Adresse vorhanden.');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Passwort ändern'),
        content: Text('Wir senden einen Link zum Ändern deines Passworts an $email.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Link senden')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) _message('Falls die Adresse registriert ist, erhältst du eine E-Mail.');
    } on FirebaseAuthException catch (e) {
      if (mounted) _message('E-Mail konnte nicht gesendet werden: ${e.message ?? e.code}');
    } catch (_) {
      if (mounted) _message('E-Mail konnte nicht gesendet werden.');
    }
  }

  void _settings() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StatefulBuilder(
      builder: (pageContext, updatePage) => Scaffold(
        backgroundColor: bg,
        appBar: AppBar(title: const Text('Sprache'), backgroundColor: bg, foregroundColor: Colors.white),
        body: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 550),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            const Text('Sprache', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Container(decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(18)),
              child: Column(children: [
                for (final entry in const [('de', 'Deutsch'), ('en', 'English'), ('ar', 'العربية')])
                  RadioListTile<String>(
                    title: Text(entry.$2, style: const TextStyle(color: Colors.white)),
                    value: entry.$1, groupValue: language,
                    activeColor: const Color(0xFF60A5FA),
                    onChanged: (value) async {
                      if (value != null) {
                        await _setLanguage(value);
                        updatePage(() {});
                      }
                    },
                  ),
              ])),
            const SizedBox(height: 16),
            const Text('Die Auswahl wird gespeichert. Weitere App-Seiten werden erst nach ihrer Übersetzung umgestellt.', style: TextStyle(color: muted)),
          ]),
        )),
      ),
    )));
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Abmelden?'),
      content: const Text('Möchtest du dich wirklich abmelden?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Abbrechen')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Abmelden')),
      ],
    ));
    if (confirm != true) return;
    try {
      await FirebaseAuth.instance.signOut();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (mounted) _message('Abmelden fehlgeschlagen.');
    }
  }

  Widget _statusTile(IconData icon, String title, bool verified, Color color) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF08376A), Color(0xFF061E3D)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFF14549B)),
      ),
      child: Column(children: [
        Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: color.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 27)),
        const SizedBox(height: 11),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 9),
        Container(padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 5), decoration: BoxDecoration(color: verified ? const Color(0xFF148A49) : const Color(0xFF8B4922), borderRadius: BorderRadius.circular(30)), child: Text(verified ? 'Ja' : 'Nein', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
      ]),
    ));
  }

  Widget _menuItem(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Padding(padding: const EdgeInsets.only(bottom: 5), child: Material(
      color: const Color(0xFF10233F),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(15), child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        child: Row(children: [
          CircleAvatar(radius: 22, backgroundColor: const Color(0xFF133F78), child: Icon(icon, color: Colors.white, size: 23)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
          ])),
          const Icon(Icons.chevron_right, color: muted),
        ]),
      )),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(title: const Text('Mein Profil'), backgroundColor: bg, foregroundColor: Colors.white),
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: userData,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const Center(child: Text('Profil konnte nicht geladen werden.', style: TextStyle(color: Colors.white)));
          final data = snapshot.data?.data() ?? {};
          final verified = data['isVerified'] == true;
          final admin = data['isAdmin'] == true;
          final emailVerified = user?.emailVerified == true;
          final secure = verified && emailVerified;
          return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: ListView(
            padding: const EdgeInsets.fromLTRB(17, 8, 17, 24),
            children: [
              Container(
                height: 194,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  image: const DecorationImage(image: AssetImage('assets/images/reichstag_nacht.png'), fit: BoxFit.cover),
                ),
                child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x9903142B), Color(0xCC03142B)])),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const CircleAvatar(radius: 33, backgroundColor: accent, child: Icon(Icons.person, color: Colors.white, size: 39)),
                    const SizedBox(height: 10),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(user?.email ?? 'Kein Benutzer', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                    const SizedBox(height: 8),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), decoration: BoxDecoration(color: const Color(0xBB134371), borderRadius: BorderRadius.circular(30)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.circle, size: 9, color: Color(0xFF32D477)), SizedBox(width: 6), Text('Aktives Konto', style: TextStyle(color: Colors.white, fontSize: 12))])),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                _statusTile(Icons.mark_email_read_outlined, 'E-Mail bestätigt', emailVerified, const Color(0xFF60A5FA)),
                const SizedBox(width: 12),
                _statusTile(Icons.verified_user_outlined, 'Identität bestätigt', verified, const Color(0xFF32D477)),
              ]),
              const SizedBox(height: 13),
              Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: const Color(0xFF083363), borderRadius: BorderRadius.circular(17), border: Border.all(color: const Color(0xFF155B9D))), child: Row(children: [
                Icon(secure ? Icons.shield : Icons.info_outline, color: secure ? const Color(0xFF38D98D) : Colors.orangeAccent, size: 34),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(secure ? 'Dein Konto ist sicher' : 'Bestätigung noch offen', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(secure ? 'Alle wichtigen Schritte sind abgeschlossen.' : 'Bitte schließe die erforderlichen Bestätigungen ab.', style: const TextStyle(color: muted, fontSize: 11)),
                ])),
              ])),
              const SizedBox(height: 22),
              const Text('Profiloptionen', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              _menuItem(Icons.person_outline, 'Persönliche Daten', 'Deine Kontodaten ansehen', () => _personalData(admin, verified)),
              _menuItem(Icons.lock_outline, 'Passwort ändern', 'Passwort sicher verwalten', _passwordReset),
              _menuItem(Icons.language, 'Sprache', 'Deutsch, English oder العربية', _settings),
              const SizedBox(height: 20),
              SizedBox(height: 52, child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE62B50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: _logout,
                icon: const Icon(Icons.logout), label: const Text('Abmelden', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              )),
            ],
          )));
        },
      ),
    );
  }
}

class _DetailsPage extends StatelessWidget {
  const _DetailsPage({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF07152B),
    appBar: AppBar(title: Text(title), backgroundColor: const Color(0xFF07152B), foregroundColor: Colors.white),
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: ListView(padding: const EdgeInsets.all(20), children: [
      Container(decoration: BoxDecoration(color: const Color(0xFF102846), borderRadius: BorderRadius.circular(18)), child: Column(children: children)),
    ]))),
  );
}
