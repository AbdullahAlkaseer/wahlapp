import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'login_screen.dart';
import '../main.dart';
import 'profile_screen.dart';
import 'parties_screen.dart';
import 'party_comparison_screen.dart';
import 'results_screen.dart';
import 'statistics_screen.dart';
import 'admin_screen.dart';
import 'identity_verification_screen.dart';
import 'voting_info_screen.dart';
import 'vote_screen.dart';
import 'dart:convert';

import 'package:http/http.dart' as http;

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String tr(BuildContext context, String de, String en, String ar) {
    final code = Localizations.localeOf(context).languageCode;
    if (code == 'ar') return ar;
    return code == 'en' ? en : de;
  }

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

    if (!context.mounted) return;
    await MyApp.of(context)?.setLanguage('de');
    if (!context.mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const LoginScreen(),
      ),
      (route) => false,
    );
  }

  Future<bool> isAdmin() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return false;

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    return doc.data()?['isAdmin'] == true;
  }

  Widget menuCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(18),
        leading: CircleAvatar(
          radius: 28,
          backgroundColor: const Color(0xFF0D47A1),
          child: Icon(
            icon,
            color: Colors.white,
            size: 28,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios),
        onTap: onTap,
      ),
    );
  }


Future<void> startBundestagswahl(
  BuildContext context,
) async {
  final user =
      FirebaseAuth.instance.currentUser;

  if (user == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(context, 'Bitte melden Sie sich zuerst an.', 'Please sign in first.', 'يرجى تسجيل الدخول أولاً.'),
        ),
      ),
    );

    return;
  }

  try {
    final token =
        await user.getIdToken();

    if (token == null) {
      throw Exception(
        tr(context, 'Firebase-Token fehlt.', 'Firebase token is missing.', 'رمز مصادقة Firebase غير موجود.'),
      );
    }

    final response =
        await http.get(
      Uri.parse(
        'http://127.0.0.1:5000'
        '/elections/btw_2025/voting-status',
      ),
      headers: {
        'Authorization':
            'Bearer $token',
      },
    );

    final data =
        jsonDecode(response.body);

    if (!context.mounted) {
      return;
    }

    if (response.statusCode != 200 ||
        data['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            data['message']?.toString() ??
                tr(context, 'Der Wahlstatus konnte nicht geladen werden.', 'Could not load voting status.', 'تعذّر تحميل حالة التصويت.'),
          ),
        ),
      );

      return;
    }

    if (data['blocked'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, 'Ihr Konto wurde gesperrt.', 'Your account has been blocked.', 'تم حظر حسابك.'),
          ),
        ),
      );

      return;
    }

    if (data['hasVoted'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, 'Sie haben bei dieser Wahl bereits abgestimmt.', 'You have already voted in this election.', 'لقد أدليت بصوتك بالفعل في هذه الانتخابات.'),
          ),
        ),
      );

      return;
    }

    if (data['isVerified'] != true) {
      final result =
          await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (context) =>
              IdentityVerificationScreen(),
        ),
      );

      if (!context.mounted) {
        return;
      }

      if (result != true) {
        return;
      }
    }

    if (!context.mounted) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            const VoteScreen(),
      ),
    );
  } catch (e) {
    debugPrint(
      'Fehler beim Öffnen der Bundestagswahl: $e',
    );

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(context, 'Die Verbindung zum Wahlserver ist fehlgeschlagen.', 'Could not connect to the election server.', 'تعذّر الاتصال بخادم الانتخابات.'),
        ),
      ),
    );
  }
}

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0x00000000),

      // =========================
      // OBERE LEISTE
      // =========================
      appBar: AppBar(
        backgroundColor: const Color(0xFF071B33),
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('Wahl-App'),

        // Profil + Abmelden
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle),
            tooltip: tr(context, 'Mein Profil', 'My profile', 'ملفي الشخصي'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ProfileScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: tr(context, 'Abmelden', 'Log out', 'تسجيل الخروج'),
            onPressed: () => logout(context),
          ),
        ],
      ),

      body: FutureBuilder<bool>(
        future: isAdmin(),
        builder: (context, snapshot) {
          final admin = snapshot.data == true;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // =========================
                    // WILLKOMMENSBEREICH
                    // =========================
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 560;
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: SizedBox(
                            width: double.infinity,
                            height: compact ? 190 : 230,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                // Reichstag-Foto: auch auf schmalen Handys sichtbar.
                                Image.asset(
                                  'assets/images/reichstag_nacht.png',
                                  fit: BoxFit.cover,
                                  alignment: Alignment.centerRight,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const ColoredBox(
                                    color: Color(0xFF142B49),
                                  ),
                                ),
                                // Dunkler Verlauf schützt die Lesbarkeit.
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      colors: [
                                        Color(0xF5081931),
                                        Color(0xD60C2341),
                                        Color(0x590C2341),
                                      ],
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.all(compact ? 20 : 30),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 4,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF60A5FA),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        tr(context, 'Willkommen zur Wahl-App', 'Welcome to WahlApp', 'مرحباً بك في تطبيق WahlApp'),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: compact ? 23 : 29,
                                          fontWeight: FontWeight.bold,
                                          shadows: const [
                                            Shadow(
                                              color: Colors.black54,
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        user?.email ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFFD4E5F8),
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 30),

                    // =========================
                    // MENÜ
                    // =========================
                    Text(
                      tr(context, 'Menü', 'Menu', 'القائمة'),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 16),

                    // =========================
                    // PARTEIEN
                    // =========================
                    // =========================
                    // BUNDESTAGSWAHL
                    // =========================
                    menuCard(
                      icon: Icons.how_to_vote,
                      title: tr(context, 'Bundestagswahl 2025', 'Federal election 2025', 'انتخابات البوندستاغ 2025'),
                      subtitle:
                          tr(context, 'Erststimme und Zweitstimme abgeben', 'Cast your first and second votes', 'الإدلاء بالصوت الأول والصوت الثاني'),
                      onTap: () {
                        startBundestagswahl(
                          context,
                        );
                      },
                    ),

                    // =========================
                    // PARTEIEN
                    // =========================
                    menuCard(
                      icon: Icons.groups,
                      title: tr(context, 'Parteien', 'Political parties', 'الأحزاب'),
                      subtitle:
                          tr(context, 'Informationen und Wahlprogramme ansehen', 'View information and election manifestos', 'عرض معلومات الأحزاب وبرامجها الانتخابية'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const PartiesScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // PARTEIENVERGLEICH
                    // =========================
                    menuCard(
                      icon: Icons.compare_arrows,
                      title: tr(context, 'Parteienvergleich', 'Compare parties', 'مقارنة الأحزاب'),
                      subtitle:
                          tr(context, 'Positionen der Parteien vergleichen', 'Compare party positions', 'مقارنة مواقف الأحزاب'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const PartyComparisonScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // INFORMATIONEN ZUR WAHL
                    // =========================
                    menuCard(
                      icon: Icons.info_outline,
                      title: tr(context, 'Informationen zur Wahl', 'Election information', 'معلومات عن الانتخابات'),
                      subtitle:
                          tr(context, 'Erststimme, Zweitstimme und Wahlgrundsätze erklärt', 'First vote, second vote and election principles explained', 'شرح الصوت الأول والثاني ومبادئ الانتخابات'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const VotingInfoScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // IDENTITÄTSPRÜFUNG
                    // =========================
                    menuCard(
                      icon: Icons.badge,
                      title: tr(context, 'Identität prüfen', 'Verify identity', 'التحقق من الهوية'),
                      subtitle:
                          tr(context, 'Personalausweis per OCR überprüfen', 'Verify your ID card using OCR', 'التحقق من بطاقة الهوية باستخدام التعرّف الضوئي على النصوص'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                IdentityVerificationScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // WAHLERGEBNISSE
                    // =========================
                    menuCard(
                      icon: Icons.bar_chart,
                      title: tr(context, 'Wahlergebnisse', 'Election results', 'نتائج الانتخابات'),
                      subtitle:
                          tr(context, 'Aktuelle Stimmenübersicht anzeigen', 'View the current vote overview', 'عرض ملخص الأصوات الحالي'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const ResultsScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // STATISTIKEN
                    // =========================
                    menuCard(
                      icon: Icons.analytics,
                      title: tr(context, 'Statistiken', 'Statistics', 'الإحصاءات'),
                      subtitle:
                          tr(context, 'Prozentwerte und Auswertung ansehen', 'View percentages and analysis', 'عرض النسب المئوية والتحليل'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const StatisticsScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // ADMIN-BEREICH
                    // =========================
                    if (admin)
                      menuCard(
                        icon: Icons.admin_panel_settings,
                        title: tr(context, 'Admin-Bereich', 'Admin area', 'لوحة الإدارة'),
                        subtitle:
                            tr(context, 'Benutzer und System verwalten', 'Manage users and system', 'إدارة المستخدمين والنظام'),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const AdminScreen(),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}