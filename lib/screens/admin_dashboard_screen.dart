import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  String tr(BuildContext context, String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  Future<Map<String, dynamic>> getDashboardData() async {
    final usersSnapshot =
        await FirebaseFirestore.instance.collection('users').get();

    final votesSnapshot =
        await FirebaseFirestore.instance.collection('votes').get();

    final partiesSnapshot =
        await FirebaseFirestore.instance.collection('parties').get();

    final Map<String, int> voteCount = {};

    for (final doc in votesSnapshot.docs) {
      final party = doc.data()['party'];
      if (party != null) {
        final partyName = party.toString();
        voteCount[partyName] = (voteCount[partyName] ?? 0) + 1;
      }
    }

    String? winner;
    int maxVotes = 0;

    voteCount.forEach((party, count) {
      if (count > maxVotes) {
        maxVotes = count;
        winner = party;
      }
    });

    return {
      'users': usersSnapshot.docs.length,
      'votes': votesSnapshot.docs.length,
      'parties': partiesSnapshot.docs.length,
      'winner': winner,
    };
  }

  Widget dashboardCard(String title, String value, IconData icon) {
    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      child: ListTile(
        leading: Icon(icon, size: 35),
        title: Text(title),
        subtitle: Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Admin-Dashboard', 'Admin Dashboard', 'لوحة تحكم المسؤول')),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: getDashboardData(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(tr(
                context,
                'Fehler beim Laden des Dashboards.',
                'Failed to load the dashboard.',
                'حدث خطأ أثناء تحميل لوحة التحكم.',
              )),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!;
          final winner = data['winner'] as String?;

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                dashboardCard(
                  tr(context, 'Benutzer', 'Users', 'المستخدمون'),
                  data['users'].toString(),
                  Icons.people,
                ),
                dashboardCard(
                  tr(context, 'Stimmen', 'Votes', 'الأصوات'),
                  data['votes'].toString(),
                  Icons.how_to_vote,
                ),
                dashboardCard(
                  tr(context, 'Parteien', 'Parties', 'الأحزاب'),
                  data['parties'].toString(),
                  Icons.groups,
                ),
                dashboardCard(
                  tr(context, 'Aktuell vorne', 'Currently leading', 'المتصدر حاليًا'),
                  winner ?? tr(context, 'Noch keine Stimmen', 'No votes yet', 'لا توجد أصوات بعد'),
                  Icons.emoji_events,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
