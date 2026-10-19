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
        errorMessage =
            error.toString().replaceFirst(
          'Exception: ',
          '',
        );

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
      return '1 Stimme';
    }

    return '$votes Stimmen';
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
                  label: const Text(
                    'Erststimme',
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
                  label: const Text(
                    'Erststimme',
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
                  label: const Text(
                    'Zweitstimme',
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
                  label: const Text(
                    'Zweitstimme',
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
              'Unbekannte Kandidatur';

      subtitle =
          item['party']?.toString() ??
              'Parteilos';

    } else {

      title =
          item['shortName']
                  ?.toString() ??
              'Unbekannte Partei';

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
                    const Text(
                  'Erneut versuchen',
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

                              const Text(
                                'Bundestagswahl 2025',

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

                              const Text(
                                'Aktueller Stand der im '
                                'Prototyp gespeicherten Stimmen',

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
                                    ? '1 abgegebener Stimmzettel'
                                    : '$totalBallots abgegebene Stimmzettel',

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
                        ? 'Ergebnisse der Erststimme'
                        : 'Ergebnisse der Zweitstimme',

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
                        ? 'Direktkandidaturen nach Anzahl der gespeicherten Erststimmen.'
                        : 'Landeslisten nach Anzahl der gespeicherten Zweitstimmen.',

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
                                  ? 'Noch keine Erststimmen vorhanden.'
                                  : 'Noch keine Zweitstimmen vorhanden.',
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
            const Text(
          'Wahlergebnisse',
        ),

        actions: [

          IconButton(
            tooltip:
                'Aktualisieren',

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