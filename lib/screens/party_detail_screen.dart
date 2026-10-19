import 'package:flutter/material.dart';

class PartyDetailScreen extends StatelessWidget {
  final String partyName;
  final String description;
  final String program;

  const PartyDetailScreen({
    super.key,
    required this.partyName,
    required this.description,
    required this.program,
  });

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

  Widget infoCard({
    required String title,
    required String text,
    required IconData icon,
  }) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(
        bottom: 18,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          18,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(
          20,
        ),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: Color(
                      0xFF243A5A,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: const Color(
                      0xFF0D47A1,
                    ),
                    size: 23,
                  ),
                ),
                const SizedBox(
                  width: 12,
                ),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 14,
            ),
            Text(
              text,
              style: const TextStyle(
                fontSize: 16,
                height: 1.5,
                color: Color(
                  0xFFE3ECFA,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) {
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
      backgroundColor: const Color(
        0xFF0B1930,
      ),
      appBar: AppBar(
        backgroundColor: const Color(
          0xFF0D47A1,
        ),
        foregroundColor: Colors.white,
        title: Text(
          partyName,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(
          20,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 850,
            ),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(
                    28,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(
                      0xFF0D47A1,
                    ),
                    borderRadius:
                        BorderRadius.circular(
                      24,
                    ),
                  ),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 44,
                        backgroundColor:
                            Colors.white,
                        child: Icon(
                          getPartyIcon(
                            partyName,
                          ),
                          color: const Color(
                            0xFF0D47A1,
                          ),
                          size: 42,
                        ),
                      ),
                      const SizedBox(
                        height: 18,
                      ),
                      Text(
                        partyName,
                        textAlign:
                            TextAlign.center,
                        style: const TextStyle(
                          color:
                              Colors.white,
                          fontSize: 30,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),
                      const SizedBox(
                        height: 8,
                      ),
                      const Text(
                        'Parteiinformationen',
                        style: TextStyle(
                          color:
                              Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(
                  height: 24,
                ),

                infoCard(
                  title:
                      'Beschreibung',
                  text:
                      description,
                  icon:
                      Icons.info_outline,
                ),

                infoCard(
                  title:
                      'Wahlprogramm',
                  text:
                      program,
                  icon:
                      Icons.article_outlined,
                ),

                Container(
                  padding: const EdgeInsets.all(
                    16,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(
                      0xFF243A5A,
                    ),
                    borderRadius:
                        BorderRadius.circular(
                      16,
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: Color(
                          0xFF0D47A1,
                        ),
                      ),
                      SizedBox(
                        width: 12,
                      ),
                      Expanded(
                        child: Text(
                          'Diese Seite dient ausschließlich '
                          'der Information. Ihre Erst- und '
                          'Zweitstimme wählen Sie im Bereich '
                          '„Bundestagswahl 2025“.',
                          style: TextStyle(
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(
                  height: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}