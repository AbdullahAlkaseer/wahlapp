import 'package:flutter/material.dart';

import '../services/election_results_service.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
  });

  @override
  State<StatisticsScreen> createState() =>
      _StatisticsScreenState();
}

class _StatisticsScreenState
    extends State<StatisticsScreen> {
  static const String electionId = 'btw_2025';

  final ElectionResultsService service =
      ElectionResultsService();

  Map<String, dynamic>? results;

  bool isLoading = true;

  String? errorMessage;

  @override
  void initState() {
    super.initState();

    loadStatistics();
  }

  Future<void> loadStatistics() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final data =
          await service.loadResults(
        electionId: electionId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        results = data;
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

  int asInt(
    dynamic value,
  ) {
    if (value is int) {
      return value;
    }

    return int.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  double asDouble(
    dynamic value,
  ) {
    if (value is double) {
      return value;
    }

    if (value is int) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  Widget metricCard({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          18,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(
          18,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor:
                  const Color(
                0xFF243A5A,
              ),
              child: Icon(
                icon,
                color:
                    Color(
                  0xFF0D47A1,
                ),
              ),
            ),
            const SizedBox(
              width: 14,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style:
                        const TextStyle(
                      fontSize: 23,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                  const SizedBox(
                    height: 3,
                  ),
                  Text(
                    label,
                    style:
                        const TextStyle(
                      color:
                          Color(0xFFB4C4DC),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget distributionCard({
    required String title,
    required String subtitle,
    required int ballots,
    required double percentage,
  }) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(
        bottom: 12,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          16,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(
          16,
        ),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style:
                            const TextStyle(
                          fontSize: 17,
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
                Text(
                  '$ballots',
                  style:
                      const TextStyle(
                    fontSize: 18,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 12,
            ),
            LinearProgressIndicator(
              value:
                  (percentage / 100).clamp(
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
            const SizedBox(
              height: 8,
            ),
            Text(
              '$ballots Stimmzettel '
              '(${percentage.toStringAsFixed(1)} %)',
              style:
                  const TextStyle(
                color:
                    Color(0xFFB4C4DC),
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
          padding: const EdgeInsets.all(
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
                    loadStatistics,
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

    final totalBallots =
        asInt(
      results?['totalBallots'],
    );

    final firstVote =
        results?['firstVote'] is Map
            ? Map<String, dynamic>.from(
                results!['firstVote'],
              )
            : <String, dynamic>{};

    final secondVote =
        results?['secondVote'] is Map
            ? Map<String, dynamic>.from(
                results!['secondVote'],
              )
            : <String, dynamic>{};

    final statistics =
        results?['statistics'] is Map
            ? Map<String, dynamic>.from(
                results!['statistics'],
              )
            : <String, dynamic>{};

    final firstResults =
        firstVote['results'] is List
            ? firstVote['results'] as List
            : <dynamic>[];

    final secondResults =
        secondVote['results'] is List
            ? secondVote['results'] as List
            : <dynamic>[];

    final constituencies =
        statistics['constituencies']
                is List
            ? statistics['constituencies']
                as List
            : <dynamic>[];

    final states =
        statistics['states'] is List
            ? statistics['states'] as List
            : <dynamic>[];

    return RefreshIndicator(
      onRefresh:
          loadStatistics,
      child: ListView(
        padding: const EdgeInsets.all(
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
                    CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.all(
                      22,
                    ),
                    decoration:
                        BoxDecoration(
                      color:
                          Color(
                        0xFF0D47A1,
                      ),
                      borderRadius:
                          BorderRadius.circular(
                        22,
                      ),
                    ),
                    child: const Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor:
                              Colors.white,
                          child: Icon(
                            Icons.analytics,
                            color:
                                Color(
                              0xFF0D47A1,
                            ),
                            size: 32,
                          ),
                        ),
                        SizedBox(
                          width: 18,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Statistiken',
                                style:
                                    TextStyle(
                                  color:
                                      Colors.white,
                                  fontSize: 22,
                                  fontWeight:
                                      FontWeight.bold,
                                ),
                              ),
                              SizedBox(
                                height: 4,
                              ),
                              Text(
                                'Auswertung der im '
                                'Uni-Prototyp gespeicherten '
                                'Stimmzettel',
                                style:
                                    TextStyle(
                                  color:
                                      Colors.white70,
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

                  LayoutBuilder(
                    builder:
                        (
                      context,
                      constraints,
                    ) {
                      final twoColumns =
                          constraints.maxWidth >
                              620;

                      final width =
                          twoColumns
                              ? (
                                      constraints
                                              .maxWidth -
                                          12
                                    ) /
                                    2
                              : constraints
                                  .maxWidth;

                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: width,
                            child:
                                metricCard(
                              icon:
                                  Icons.how_to_vote,
                              value:
                                  '$totalBallots',
                              label:
                                  'Abgegebene Stimmzettel',
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child:
                                metricCard(
                              icon:
                                  Icons.person,
                              value:
                                  '${firstResults.length}',
                              label:
                                  'Kandidaturen mit Erststimmen',
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child:
                                metricCard(
                              icon:
                                  Icons.groups,
                              value:
                                  '${secondResults.length}',
                              label:
                                  'Parteien mit Zweitstimmen',
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child:
                                metricCard(
                              icon:
                                  Icons.map,
                              value:
                                  '${constituencies.length}',
                              label:
                                  'Wahlkreise im Datensatz',
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(
                    height: 28,
                  ),

                  const Text(
                    'Verteilung nach Bundesland',
                    style:
                        TextStyle(
                      fontSize: 21,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 6,
                  ),

                  Text(
                    states.isEmpty
                        ? 'Noch keine Daten vorhanden.'
                        : '${states.length} '
                            '${states.length == 1 ? 'Bundesland' : 'Bundesländer'} '
                            'im aktuellen Datensatz.',
                    style:
                        const TextStyle(
                      color:
                          Color(0xFFB4C4DC),
                    ),
                  ),

                  const SizedBox(
                    height: 14,
                  ),

                  ...states.map(
                    (rawState) {
                      final state =
                          Map<String, dynamic>
                              .from(
                        rawState,
                      );

                      return distributionCard(
                        title:
                            state['name']
                                    ?.toString() ??
                                'Unbekannt',
                        subtitle: '',
                        ballots:
                            asInt(
                          state['ballots'],
                        ),
                        percentage:
                            asDouble(
                          state['percentage'],
                        ),
                      );
                    },
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  const Text(
                    'Verteilung nach Wahlkreis',
                    style:
                        TextStyle(
                      fontSize: 21,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 6,
                  ),

                  const Text(
                    'Anzahl der gespeicherten '
                    'Stimmzettel je Wahlkreis.',
                    style:
                        TextStyle(
                      color:
                          Color(0xFFB4C4DC),
                    ),
                  ),

                  const SizedBox(
                    height: 14,
                  ),

                  ...constituencies.map(
                    (rawConstituency) {
                      final constituency =
                          Map<String, dynamic>
                              .from(
                        rawConstituency,
                      );

                      return distributionCard(
                        title:
                            '${constituency['nummer']} - '
                            '${constituency['name']}',
                        subtitle:
                            constituency[
                                        'bundesland']
                                    ?.toString() ??
                                '',
                        ballots:
                            asInt(
                          constituency[
                              'ballots'],
                        ),
                        percentage:
                            asDouble(
                          constituency[
                              'percentage'],
                        ),
                      );
                    },
                  ),

                  if (totalBallots == 0)
                    const Card(
                      child: Padding(
                        padding:
                            EdgeInsets.all(
                          24,
                        ),
                        child: Center(
                          child: Text(
                            'Noch keine Stimmen vorhanden.',
                          ),
                        ),
                      ),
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
          'Statistiken',
        ),
        actions: [
          IconButton(
            tooltip:
                'Aktualisieren',
            onPressed:
                isLoading
                    ? null
                    : loadStatistics,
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