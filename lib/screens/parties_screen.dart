import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'party_detail_screen.dart';

class PartiesScreen extends StatefulWidget {
  const PartiesScreen({super.key});

  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  String searchQuery = '';

  String get language => Localizations.localeOf(context).languageCode;

  String tr(String de, String en, String ar) {
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  String localizedText(String german, String englishText, String arabicText) {
    if (language == 'ar' && arabicText.trim().isNotEmpty) {
      return arabicText;
    }
    if (language == 'en' && englishText.trim().isNotEmpty) {
      return englishText;
    }
    return german;
  }

  IconData getPartyIcon(String name) {
    switch (name) {
      case 'CDU':
        return Icons.business;
      case 'SPD':
        return Icons.people;
      case 'Grüne':
        return Icons.eco;
      case 'FDP':
        return Icons.lightbulb;
      case 'AfD':
        return Icons.flag;
      case 'Die Linke':
        return Icons.handshake;
      case 'BSW':
        return Icons.account_balance;
      default:
        return Icons.groups;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B1930),
        cardColor: const Color(0xFF192A43),
        canvasColor: const Color(0xFF0B1930),
        textTheme: Theme.of(context).textTheme.apply(
          bodyColor: const Color(0xFFF5F8FF),
          displayColor: const Color(0xFFF5F8FF),
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF79B8FF),
          brightness: Brightness.dark,
          surface: const Color(0xFF192A43),
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0B1930),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0D47A1),
          foregroundColor: Colors.white,
          title: Text(tr('Parteien', 'Political parties', 'الأحزاب السياسية')),
        ),
        body: Column(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: tr('Partei suchen...', 'Search for a party...', 'ابحث عن حزب...'),
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: const Color(0xFF192A43),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (value) {
                      setState(() {
                        searchQuery = value.toLowerCase().trim();
                      });
                    },
                  ),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('parties').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(tr(
                        'Fehler beim Laden der Parteien',
                        'Error loading political parties',
                        'حدث خطأ أثناء تحميل الأحزاب السياسية',
                      )),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final parties = snapshot.data!.docs.where((doc) {
                    final party = doc.data() as Map<String, dynamic>;
                    final name = (party['name'] ?? '').toString();
                    final description = localizedText(
                      (party['description'] ?? '').toString(),
                      (party['description_en'] ?? '').toString(),
                      (party['description_ar'] ?? '').toString(),
                    );
                    return name.toLowerCase().contains(searchQuery) ||
                        description.toLowerCase().contains(searchQuery);
                  }).toList();

                  if (parties.isEmpty) {
                    return Center(
                      child: Text(
                        tr('Keine Partei gefunden.', 'No political party found.', 'لم يتم العثور على أي حزب.'),
                        style: const TextStyle(fontSize: 16),
                      ),
                    );
                  }

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: parties.length,
                        itemBuilder: (context, index) {
                          final party = parties[index].data() as Map<String, dynamic>;

                          final name = (party['name'] ?? '').toString();
                          final description = (party['description'] ?? '').toString();
                          final program = (party['program'] ?? '').toString();
                          final descriptionEn = (party['description_en'] ?? '').toString();
                          final programEn = (party['program_en'] ?? '').toString();
                          final descriptionAr = (party['description_ar'] ?? '').toString();
                          final programAr = (party['program_ar'] ?? '').toString();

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
                                child: Icon(getPartyIcon(name), color: Colors.white),
                              ),
                              title: Text(
                                name,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                localizedText(description, descriptionEn, descriptionAr),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.arrow_forward_ios),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => PartyDetailScreen(
                                      partyName: name,
                                      description: description,
                                      program: program,
                                      descriptionEn: descriptionEn,
                                      programEn: programEn,
                                      descriptionAr: descriptionAr,
                                      programAr: programAr,
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
