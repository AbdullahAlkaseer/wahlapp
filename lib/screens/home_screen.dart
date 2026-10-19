import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'login_screen.dart';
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

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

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
      const SnackBar(
        content: Text(
          'Bitte melden Sie sich zuerst an.',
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
        'Firebase-Token fehlt.',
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
                'Der Wahlstatus konnte nicht geladen werden.',
          ),
        ),
      );

      return;
    }

    if (data['blocked'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ihr Konto wurde gesperrt.',
          ),
        ),
      );

      return;
    }

    if (data['hasVoted'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sie haben bei dieser Wahl bereits abgestimmt.',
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
              const IdentityVerificationScreen(),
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
      const SnackBar(
        content: Text(
          'Die Verbindung zum Wahlserver ist fehlgeschlagen.',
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
            tooltip: 'Mein Profil',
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
            tooltip: 'Abmelden',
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
                                        'Willkommen zur Wahl-App',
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
                    const Text(
                      'Menü',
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
                      title: 'Bundestagswahl 2025',
                      subtitle:
                          'Erststimme und Zweitstimme abgeben',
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
                      title: 'Parteien',
                      subtitle:
                          'Informationen und Wahlprogramme ansehen',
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
                      title: 'Parteienvergleich',
                      subtitle:
                          'Positionen der Parteien vergleichen',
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
                      title: 'Informationen zur Wahl',
                      subtitle:
                          'Erststimme, Zweitstimme und Wahlgrundsätze erklärt',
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
                      title: 'Identität prüfen',
                      subtitle:
                          'Personalausweis per OCR überprüfen',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const IdentityVerificationScreen(),
                          ),
                        );
                      },
                    ),

                    // =========================
                    // WAHLERGEBNISSE
                    // =========================
                    menuCard(
                      icon: Icons.bar_chart,
                      title: 'Wahlergebnisse',
                      subtitle:
                          'Aktuelle Stimmenübersicht anzeigen',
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
                      title: 'Statistiken',
                      subtitle:
                          'Prozentwerte und Auswertung ansehen',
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
                        title: 'Admin-Bereich',
                        subtitle:
                            'Benutzer und System verwalten',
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