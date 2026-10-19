import 'package:flutter/material.dart';

import '../services/election_results_service.dart';


class ResultsScreen extends StatefulWidget {
  const ResultsScreen({
    super.key,
  });

  @override
  State<ResultsScreen> createState() =>
      _ResultsScreenState();
}


class _ResultsScreenState
    extends State<ResultsScreen> {

  String tr(String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  static const String electionId =
      'btw_2025';

  final ElectionResultsService service =
      ElectionResultsService();

  Map<String, dynamic>? results;

  bool isLoading = true;

  String? errorMessage;

  String selectedVoteType =
      'second';


  @override
  void initState() {
    super.initState();

    loadResults();
  }


  Future<void> loadResults() async {

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {

      final loadedResults =
          await service.loadResults(
        electionId: electionId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        results = loadedResults;
        isLoading = false;
      });

    } catch (error) {

      if (!mounted) {
        return;
      }

      setState(() {
        errorMessage = error.toString().replaceFirst('Exception: ', '');

        isLoading = false;
      });
    }
  }


  int get totalBallots {

    final value =
        results?['totalBallots'];

    if (value is int) {
      return value;
    }

    return int.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }


  List<dynamic> get currentResults {

    if (results == null) {
      return [];
    }

    final section =
        selectedVoteType == 'first'
            ? results!['firstVote']
            : results!['secondVote'];

    if (section is! Map) {
      return [];
    }

    final list =
        section['results'];

    if (list is List) {
      return list;
    }

    return [];
  }


  String voteText(
    int votes,
  ) {

    if (votes == 1) {
      return tr('1 Stimme', '1 vote', 'صوت واحد');
    }

    return tr('$votes Stimmen', '$votes votes', '$votes أصوات');
  }


  Widget buildVoteSelector() {

    final firstSelected =
        selectedVoteType == 'first';

    return Row(
      children: [

        Expanded(
          child: firstSelected
              ? ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(
                    Icons.person,
                  ),
                  label: Text(
                    tr('Erststimme', 'First vote', 'الصوت الأول'),
                  ),
                  style:
                      ElevatedButton.styleFrom(
                    backgroundColor:
                        const Color(
                      0xFF0D47A1,
                    ),
                    foregroundColor:
                        Colors.white,
                    padding:
                        const EdgeInsets
                            .symmetric(
                      vertical: 14,
                    ),
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      selectedVoteType =
                          'first';
                    });
                  },
                  icon: const Icon(
                    Icons.person,
                  ),
                  label: Text(
                    tr('Erststimme', 'First vote', 'الصوت الأول'),
                  ),
                  style:
                      OutlinedButton
                          .styleFrom(
                    padding:
                        const EdgeInsets
                            .symmetric(
                      vertical: 14,
                    ),
                  ),
                ),
        ),

        const SizedBox(
          width: 12,
        ),

        Expanded(
          child: !firstSelected
              ? ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(
                    Icons.groups,
                  ),
                  label: Text(
                    tr('Zweitstimme', 'Second vote', 'الصوت الثاني'),
                  ),
                  style:
                      ElevatedButton.styleFrom(
                    backgroundColor:
                        const Color(
                      0xFF0D47A1,
                    ),
                    foregroundColor:
                        Colors.white,
                    padding:
                        const EdgeInsets
                            .symmetric(
                      vertical: 14,
                    ),
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      selectedVoteType =
                          'second';
                    });
                  },
                  icon: const Icon(
                    Icons.groups,
                  ),
                  label: Text(
                    tr('Zweitstimme', 'Second vote', 'الصوت الثاني'),
                  ),
                  style:
                      OutlinedButton
                          .styleFrom(
                    padding:
                        const EdgeInsets
                            .symmetric(
                      vertical: 14,
                    ),
                  ),
                ),
        ),
      ],
    );
  }


  Widget buildResultCard(
    Map<String, dynamic> item,
    int index,
  ) {

    final votes =
        int.tryParse(
          item['votes']?.toString() ??
              '0',
        ) ??
        0;

    final percentage =
        double.tryParse(
          item['percentage']
                  ?.toString() ??
              '0',
        ) ??
        0;

    final String title;

    final String subtitle;

    if (selectedVoteType == 'first') {

      title =
          item['name']?.toString() ??
              tr('Unbekannte Kandidatur', 'Unknown candidate', 'مرشح غير معروف');

      subtitle =
          item['party']?.toString() ??
              tr('Parteilos', 'Independent', 'مستقل');

    } else {

      title =
          item['shortName']
                  ?.toString() ??
              tr('Unbekannte Partei', 'Unknown party', 'حزب غير معروف');

      final fullName =
          item['name']?.toString() ??
              '';

      subtitle =
          fullName == title
              ? ''
              : fullName;
    }


    return Card(
      elevation: 3,

      margin:
          const EdgeInsets.only(
        bottom: 14,
      ),

      shape:
          RoundedRectangleBorder(
        borderRadius:
            BorderRadius.circular(
          18,
        ),
      ),

      child: Padding(
        padding:
            const EdgeInsets.all(
          18,
        ),

        child: Column(
          children: [

            Row(
              children: [

                CircleAvatar(
                  radius: 22,

                  backgroundColor:
                      const Color(
                    0xFF243A5A,
                  ),

                  child: Text(
                    '${index + 1}',
                    style:
                        const TextStyle(
                      color:
                          Color(
                        0xFF0D47A1,
                      ),
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),

                const SizedBox(
                  width: 14,
                ),

                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,

                    children: [

                      Text(
                        title,

                        style:
                            const TextStyle(
                          fontSize: 18,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      if (subtitle.isNotEmpty)
                        const SizedBox(
                          height: 3,
                        ),

                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,

                          style:
                              const TextStyle(
                            color:
                                Color(0xFFB4C4DC),
                          ),
                        ),
                    ],
                  ),
                ),

                Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.end,

                  children: [

                    Text(
                      voteText(
                        votes,
                      ),

                      style:
                          const TextStyle(
                        fontSize: 16,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),

                    const SizedBox(
                      height: 3,
                    ),

                    Text(
                      '${percentage.toStringAsFixed(1)} %',

                      style:
                          const TextStyle(
                        color:
                            const Color(0xFFB4C4DC),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(
              height: 14,
            ),

            LinearProgressIndicator(
              value:
                  (percentage / 100)
                      .clamp(
                0.0,
                1.0,
              ),

              minHeight: 8,

              borderRadius:
                  BorderRadius.circular(
                8,
              ),

              backgroundColor:
                  const Color(
                0xFF34445E,
              ),

              valueColor:
                  const AlwaysStoppedAnimation<
                      Color>(
                Color(
                  0xFF0D47A1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }


  Widget buildContent() {

    if (isLoading) {

      return const Center(
        child:
            CircularProgressIndicator(),
      );
    }


    if (errorMessage != null) {

      return Center(
        child: Padding(
          padding:
              const EdgeInsets.all(
            24,
          ),

          child: Column(
            mainAxisSize:
                MainAxisSize.min,

            children: [

              const Icon(
                Icons.error_outline,
                size: 52,
                color: Colors.red,
              ),

              const SizedBox(
                height: 14,
              ),

              Text(
                errorMessage!,
                textAlign:
                    TextAlign.center,
              ),

              const SizedBox(
                height: 20,
              ),

              ElevatedButton.icon(
                onPressed:
                    loadResults,

                icon:
                    const Icon(
                  Icons.refresh,
                ),

                label:
                    Text(
                  tr('Erneut versuchen', 'Try again', 'إعادة المحاولة'),
                ),
              ),
            ],
          ),
        ),
      );
    }


    final data =
        currentResults;


    return RefreshIndicator(
      onRefresh:
          loadResults,

      child: ListView(
        padding:
            const EdgeInsets.all(
          20,
        ),

        children: [

          Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(
                maxWidth: 900,
              ),

              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .stretch,

                children: [

                  Container(
                    padding:
                        const EdgeInsets
                            .all(
                      22,
                    ),

                    decoration:
                        BoxDecoration(
                      color:
                          Color(
                        0xFF0D47A1,
                      ),

                      borderRadius:
                          BorderRadius
                              .circular(
                        22,
                      ),
                    ),

                    child: Row(
                      children: [

                        const CircleAvatar(
                          radius: 30,
                          backgroundColor:
                              Colors.white,

                          child: Icon(
                            Icons.bar_chart,
                            color:
                                Color(
                              0xFF0D47A1,
                            ),
                            size: 32,
                          ),
                        ),

                        const SizedBox(
                          width: 18,
                        ),

                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment
                                    .start,

                            children: [

                              Text(
                                tr('Bundestagswahl 2025', 'German federal election 2025', 'انتخابات البوندستاغ 2025'),

                                style:
                                    TextStyle(
                                  color:
                                      Colors.white,
                                  fontSize: 22,
                                  fontWeight:
                                      FontWeight
                                          .bold,
                                ),
                              ),

                              const SizedBox(
                                height: 4,
                              ),

                              Text(
                                tr('Aktueller Stand der im Prototyp gespeicherten Stimmen', 'Current results of votes stored in the prototype', 'النتائج الحالية للأصوات المحفوظة في النسخة التجريبية'),

                                style:
                                    TextStyle(
                                  color:
                                      Colors
                                          .white70,
                                ),
                              ),

                              const SizedBox(
                                height: 10,
                              ),

                              Text(
                                totalBallots == 1
                                    ? tr('1 abgegebener Stimmzettel', '1 ballot cast', 'ورقة اقتراع واحدة مُدلى بها')
                                    : tr('$totalBallots abgegebene Stimmzettel', '$totalBallots ballots cast', '$totalBallots أوراق اقتراع مُدلى بها'),

                                style:
                                    const TextStyle(
                                  color:
                                      Colors.white,
                                  fontWeight:
                                      FontWeight
                                          .bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  buildVoteSelector(),

                  const SizedBox(
                    height: 20,
                  ),

                  Text(
                    selectedVoteType ==
                            'first'
                        ? tr('Ergebnisse der Erststimme', 'First vote results', 'نتائج الصوت الأول')
                        : tr('Ergebnisse der Zweitstimme', 'Second vote results', 'نتائج الصوت الثاني'),

                    style:
                        const TextStyle(
                      fontSize: 21,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 6,
                  ),

                  Text(
                    selectedVoteType ==
                            'first'
                        ? tr('Direktkandidaturen nach Anzahl der gespeicherten Erststimmen.', 'Direct candidates ranked by stored first votes.', 'ترتيب المرشحين المباشرين حسب عدد أصوات الاختيار الأول المسجلة.')
                        : tr('Landeslisten nach Anzahl der gespeicherten Zweitstimmen.', 'Party lists ranked by stored second votes.', 'ترتيب القوائم الحزبية حسب عدد أصوات الاختيار الثاني المسجلة.'),

                    style:
                        const TextStyle(
                      color:
                          Color(0xFFB4C4DC),
                    ),
                  ),

                  const SizedBox(
                    height: 16,
                  ),

                  if (data.isEmpty)
                    Card(
                      child: Padding(
                        padding:
                            const EdgeInsets
                                .all(
                          24,
                        ),

                        child: Column(
                          children: [

                            const Icon(
                              Icons
                                  .how_to_vote_outlined,
                              size: 46,
                              color:
                                  Colors
                                      .black45,
                            ),

                            const SizedBox(
                              height: 12,
                            ),

                            Text(
                              selectedVoteType ==
                                      'first'
                                  ? tr('Noch keine Erststimmen vorhanden.', 'No first votes recorded yet.', 'لم تُسجّل أي أصوات أولى بعد.')
                                  : tr('Noch keine Zweitstimmen vorhanden.', 'No second votes recorded yet.', 'لم تُسجّل أي أصوات ثانية بعد.'),
                            ),
                          ],
                        ),
                      ),
                    ),

                  ...data
                      .asMap()
                      .entries
                      .map(
                    (entry) {

                      return buildResultCard(
                        Map<String, dynamic>
                            .from(
                          entry.value,
                        ),
                        entry.key,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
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
      child: Builder(
        builder: (context) => Scaffold(
      backgroundColor:
          const Color(
        0xFF0B1930,
      ),

      appBar: AppBar(
        backgroundColor:
            const Color(
          0xFF0D47A1,
        ),

        foregroundColor:
            Colors.white,

        title:
            Text(
          tr('Wahlergebnisse', 'Election results', 'نتائج الانتخابات'),
        ),

        actions: [

          IconButton(
            tooltip:
                tr('Aktualisieren', 'Refresh', 'تحديث'),

            onPressed:
                isLoading
                    ? null
                    : loadResults,

            icon:
                const Icon(
              Icons.refresh,
            ),
          ),
        ],
      ),

      body:
          buildContent(),
    ),
      ),
    );
  }
}