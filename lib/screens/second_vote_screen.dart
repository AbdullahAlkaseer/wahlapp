import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/voting_countdown.dart';

class SecondVoteScreen extends StatefulWidget {
  final String electionId;
  final String bundesland;
  final VotingCountdown? countdown;

  const SecondVoteScreen({
    super.key,
    required this.electionId,
    required this.bundesland,
    this.countdown,
  });

  @override
  State<SecondVoteScreen> createState() => _SecondVoteScreenState();
}

class _SecondVoteScreenState extends State<SecondVoteScreen> {
  bool isLoading = true;
  String? errorMessage;
  List<Map<String, dynamic>> partyLists = [];
  String? selectedPartyId;

  String tr(String de, String en, String ar) {
    final code = Localizations.localeOf(context).languageCode;
    if (code == 'ar') return ar;
    if (code == 'en') return en;
    return de;
  }

  @override
  void initState() {
    super.initState();
    loadPartyLists();
  }

  Future<void> loadPartyLists() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final url = Uri.parse(
        'http://127.0.0.1:5000/elections/${widget.electionId}/party-lists',
      ).replace(queryParameters: {'bundesland': widget.bundesland});

      final response = await http.get(url);
      final data = jsonDecode(response.body);

      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message']?.toString() ??
            tr('Die Landeslisten konnten nicht geladen werden.',
                'The state party lists could not be loaded.', 'تعذر تحميل قوائم الولايات.'));
      }

      final raw = data['partyLists'];
      if (raw is! List) {
        throw Exception(tr('Der Server hat ungültige Wahldaten geliefert.',
            'The server returned invalid election data.', 'أرسل الخادم بيانات انتخابية غير صالحة.'));
      }

      final loaded = raw
          .map<Map<String, dynamic>>(
            (item) => Map<String, dynamic>.from(item),
          )
          .toList();

      if (!mounted) return;
      setState(() {
        partyLists = loaded;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        errorMessage = error.toString().replaceFirst('Exception: ', '');
        isLoading = false;
      });
    }
  }

  Map<String, dynamic>? get selectedParty {
    if (selectedPartyId == null) return null;
    for (final party in partyLists) {
      if (party['id'].toString() == selectedPartyId) return party;
    }
    return null;
  }

  void continueWithSelection() {
    if (widget.countdown != null && widget.countdown!.value <= 0) return;
    final party = selectedParty;
    if (party == null) return;
    Navigator.pop(context, {
      'partyId': party['id'].toString(),
      'shortName': party['shortName'],
      'name': party['name'],
      'position': party['position'],
    });
  }

  Widget buildLoading() => const Center(child: CircularProgressIndicator());

  Widget buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 52, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              errorMessage ?? tr('Ein Fehler ist aufgetreten.', 'An error occurred.', 'حدث خطأ.'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: loadPartyLists,
              icon: const Icon(Icons.refresh),
              label: Text(tr('Erneut versuchen', 'Try again', 'إعادة المحاولة')),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildPartyCard(Map<String, dynamic> party) {
    final partyId = party['id'].toString();
    final shortName = party['shortName']?.toString() ?? '';
    final fullName = party['name']?.toString() ?? '';
    final position = party['position']?.toString() ?? '';
    final selected = selectedPartyId == partyId;

    return Material(
      color: selected ? const Color(0xFF243A5A) : const Color(0xFF18273F),
      elevation: selected ? 4 : 2,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => selectedPartyId = partyId),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? const Color(0xFF0D47A1) : const Color(0xFF34445E),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF0D47A1) : const Color(0xFF243A5A),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  position,
                  style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFF60A5FA),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shortName,
                      style: const TextStyle(
                        fontSize: 17,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      fullName,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFFABBAD0),
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${tr('Listenplatz', 'List position', 'الترتيب في القائمة')} $position',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF60A5FA),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Radio<String>(
                value: partyId,
                groupValue: selectedPartyId,
                activeColor: const Color(0xFF60A5FA),
                onChanged: (value) => setState(() => selectedPartyId = value),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildMainContent() {
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                child: Card(
                  elevation: 4,
                  color: const Color(0xFF18273F),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 35,
                          backgroundColor: Color(0xFF0D47A1),
                          child: Icon(Icons.groups, color: Colors.white, size: 34),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          tr('Zweitstimme', 'Second vote', 'الصوت الثاني'),
                          style: const TextStyle(
                            fontSize: 28,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('Wählen Sie eine Landesliste für Ihr Bundesland.',
                              'Choose a party list for your federal state.', 'اختر قائمة حزبية لولايتك.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Color(0xFFABBAD0),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                          decoration: BoxDecoration(
                            color: const Color(0xFF243A5A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            widget.bundesland,
                            style: const TextStyle(
                              color: Color(0xFF60A5FA),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${partyLists.length} ${tr('Landeslisten', 'state party lists', 'قوائم الولايات')}',
                          style: const TextStyle(color: Color(0xFFABBAD0)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr('Landeslisten', 'State party lists', 'قوائم الولايات'),
                      style: const TextStyle(
                        fontSize: 21,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      tr('Die Reihenfolge entspricht der amtlichen Reihenfolge für dieses Bundesland.',
                          'The order follows the official ballot order for this federal state.', 'يتوافق الترتيب مع الترتيب الرسمي لورقة الاقتراع في هذه الولاية.'),
                      style: const TextStyle(color: Color(0xFFABBAD0)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    for (final party in partyLists) ...[
                      buildPartyCard(party),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: selectedPartyId == null ? null : continueWithSelection,
                        icon: const Icon(Icons.arrow_forward),
                        label: Text(
                          tr('Weiter zur Zusammenfassung', 'Continue to summary', 'المتابعة إلى الملخص'),
                          style: const TextStyle(fontSize: 16),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D47A1),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clock = widget.countdown;
    if (clock == null) return _buildScreen(null);
    return ValueListenableBuilder<int>(valueListenable: clock, builder: (context, seconds, _) => _buildScreen(seconds));
  }

  Widget _buildScreen(int? seconds) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1930),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: Text(tr('Zweitstimme', 'Second vote', 'الصوت الثاني')),
      ),
      bottomNavigationBar: seconds != null && seconds > 0 ? SafeArea(child: Container(color: const Color(0xFF18273F), padding: const EdgeInsets.all(12), child: Text('${tr('Verbleibende Wahlzeit', 'Time left to vote', 'الوقت المتبقي للتصويت')}: ${VotingCountdown.format(seconds)}', textAlign: TextAlign.center, style: TextStyle(color: seconds <= 60 ? Colors.orangeAccent : Colors.white, fontWeight: FontWeight.bold)))) : null,
      body: seconds != null && seconds <= 0 ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(tr('Wahlfreigabe abgelaufen. Bitte identifizieren Sie sich erneut.', 'Voting authorization expired. Verify again.', 'انتهت صلاحية التصويت. تحقق مجدداً.'), style: const TextStyle(color: Colors.white), textAlign: TextAlign.center), const SizedBox(height: 16), FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Zurück', 'Back', 'رجوع')))]))) : isLoading
          ? buildLoading()
          : errorMessage != null
              ? buildError()
              : buildMainContent(),
    );
  }
}
