import 'package:flutter/material.dart';

class VotingInfoScreen extends StatelessWidget {
  const VotingInfoScreen({super.key});

  String tr(BuildContext context, String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  Widget infoCard({
    required IconData icon,
    required String title,
    required String text,
  }) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFF0D47A1),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    text,
                    style: const TextStyle(fontSize: 15, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
          title: Text(tr(context, 'Informationen zur Wahl',
              'Election information', 'معلومات عن الانتخابات')),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context,
                        'Wie funktioniert die Bundestagswahl?',
                        'How does the German federal election work?',
                        'كيف تجري انتخابات البوندستاغ الألماني؟'),
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(context,
                        'Hier findest du grundlegende und neutral '
                        'formulierte Informationen zum Wahlvorgang.',
                        'Here you will find basic and neutrally '
                        'presented information about the voting process.',
                        'ستجد هنا معلومات أساسية ومحايدة عن عملية التصويت.'),
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 25),
                  infoCard(
                    icon: Icons.looks_one,
                    title: tr(context, 'Erststimme', 'First vote', 'الصوت الأول'),
                    text: tr(context,
                        'Mit der Erststimme wird eine Person aus dem '
                        'eigenen Wahlkreis gewählt.',
                        'The first vote is used to choose a candidate '
                        'from your constituency.',
                        'يُستخدم الصوت الأول لاختيار مرشح أو مرشحة من دائرتك الانتخابية.'),
                  ),
                  infoCard(
                    icon: Icons.looks_two,
                    title: tr(context, 'Zweitstimme', 'Second vote', 'الصوت الثاني'),
                    text: tr(context,
                        'Mit der Zweitstimme wird die Landesliste '
                        'einer Partei gewählt. Die Zweitstimme ist '
                        'maßgeblich für die Sitzverteilung im '
                        'Deutschen Bundestag.',
                        'The second vote is used to choose a party '
                        'list in your federal state. The second vote '
                        'is decisive for the distribution of seats '
                        'in the German Bundestag.',
                        'يُستخدم الصوت الثاني لاختيار قائمة أحد الأحزاب في ولايتك. '
                        'ويُعد الصوت الثاني العامل الحاسم في توزيع المقاعد في البوندستاغ الألماني.'),
                  ),
                  infoCard(
                    icon: Icons.lock,
                    title: tr(context, 'Geheime Wahl', 'Secret ballot', 'سرية الاقتراع'),
                    text: tr(context,
                        'Die Wahl ist geheim. Es soll nicht '
                        'nachvollziehbar sein, wie eine einzelne '
                        'Person gewählt hat.',
                        'Voting is secret. It should not be possible '
                        'to determine how an individual person voted.',
                        'التصويت سري، ولا ينبغي أن يكون من الممكن معرفة كيف صوّت أي شخص بعينه.'),
                  ),
                  infoCard(
                    icon: Icons.balance,
                    title: tr(context, 'Freie Wahlentscheidung',
                        'Freedom of choice', 'حرية الاختيار'),
                    text: tr(context,
                        'Die Wahlentscheidung wird von der wählenden '
                        'Person selbst getroffen. Diese App gibt '
                        'keine Empfehlung für eine Partei oder '
                        'eine Kandidatin beziehungsweise einen Kandidaten.',
                        'Each voter makes their own voting decision. '
                        'This app does not recommend any political '
                        'party or candidate.',
                        'يتخذ كل ناخب قراره الانتخابي بنفسه. ولا يوصي هذا التطبيق بأي حزب سياسي أو مرشح أو مرشحة.'),
                  ),
                  infoCard(
                    icon: Icons.info_outline,
                    title: tr(context, 'Hinweis', 'Notice', 'ملاحظة'),
                    text: tr(context,
                        'Diese Seite dient der allgemeinen Information '
                        'und stellt keine Wahlempfehlung dar.',
                        'This page is for general information only '
                        'and does not constitute a voting recommendation.',
                        'هذه الصفحة مخصصة للمعلومات العامة فقط، ولا تمثل توصية انتخابية.'),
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
