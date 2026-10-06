import 'dart:convert';

import 'voting_info_screen.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;


class VoteScreen extends StatefulWidget {
  final String partyName;

  const VoteScreen({
    super.key,
    required this.partyName,
  });

  @override
  State<VoteScreen> createState() {
    return _VoteScreenState();
  }
}


class _VoteScreenState extends State<VoteScreen> {
  int currentStep = 0;

  // Adresse
  final TextEditingController strasseController =
      TextEditingController();

  final TextEditingController hausnummerController =
      TextEditingController();

  final TextEditingController plzController =
      TextEditingController();

  final TextEditingController ortController =
      TextEditingController();

  // Wahlkreis
  String? wahlkreisName;
  int? wahlkreisNummer;

  // Kandidaten
  List<dynamic> candidates = [];

  String? selectedCandidateName;
  String? selectedCandidateParty;

  // Ladezustände
  bool isLoading = false;
  bool candidatesLoading = false;


  // ============================================
  // WAHLKREIS FINDEN
  // ============================================

  Future<void> findeWahlkreis() async {
    String strasse =
        strasseController.text.trim();

    String hausnummer =
        hausnummerController.text.trim();

    String plz =
        plzController.text.trim();

    String ort =
        ortController.text.trim();

    if (strasse.isEmpty ||
        hausnummer.isEmpty ||
        plz.isEmpty ||
        ort.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte füllen Sie alle Felder aus.',
          ),
        ),
      );

      return;
    }

    setState(() {
      isLoading = true;

      wahlkreisName = null;
      wahlkreisNummer = null;

      candidates = [];

      selectedCandidateName = null;
      selectedCandidateParty = null;
    });

    try {
      final response = await http.post(
        Uri.parse(
          'http://127.0.0.1:5000/geocode',
        ),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'strasse': strasse,
          'hausnummer': hausnummer,
          'plz': plz,
          'ort': ort,
        }),
      );

      final data =
          jsonDecode(response.body);

      if (!mounted) {
        return;
      }

      if (response.statusCode == 200 &&
          data['success'] == true &&
          data['wahlkreis'] != null) {
        setState(() {
          wahlkreisName =
              data['wahlkreis']['name'];

          wahlkreisNummer =
              data['wahlkreis']['nummer'];
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ihr Wahlkreis konnte nicht gefunden werden.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Die Verbindung zum Server ist fehlgeschlagen.',
          ),
        ),
      );
    }

    if (!mounted) {
      return;
    }

    setState(() {
      isLoading = false;
    });
  }


  // ============================================
  // KANDIDATEN LADEN
  // ============================================

  Future<void> ladeKandidaten() async {
    if (wahlkreisNummer == null) {
      return;
    }

    setState(() {
      candidatesLoading = true;
    });

    try {
      final response = await http.get(
        Uri.parse(
          'http://127.0.0.1:5000/candidates/$wahlkreisNummer',
        ),
      );

      final data =
          jsonDecode(response.body);

      if (!mounted) {
        return;
      }

      if (response.statusCode == 200 &&
          data['success'] == true) {
        List<dynamic> neueKandidaten =
            data['candidates'] ?? [];

        if (neueKandidaten.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Für Ihren Wahlkreis wurden keine Direktkandidaten gefunden.',
              ),
            ),
          );

          setState(() {
            candidatesLoading = false;
          });

          return;
        }

        setState(() {
          candidates = neueKandidaten;
          currentStep = 2;
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Die Direktkandidaten konnten nicht geladen werden.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Die Verbindung zum Server ist fehlgeschlagen.',
          ),
        ),
      );
    }

    if (!mounted) {
      return;
    }

    setState(() {
      candidatesLoading = false;
    });
  }


  // ============================================
  // CONTROLLER ENTFERNEN
  // ============================================

  @override
  void dispose() {
    strasseController.dispose();
    hausnummerController.dispose();
    plzController.dispose();
    ortController.dispose();

    super.dispose();
  }


  // ============================================
  // SCHRITT 1
  // ERKLÄRUNG
  // ============================================

  Widget showExplanation() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),

        child: Card(
          elevation: 5,

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),

          child: Padding(
            padding: const EdgeInsets.all(28),

            child: Column(
              mainAxisSize: MainAxisSize.min,

              children: [

                const CircleAvatar(
                  radius: 38,
                  backgroundColor: Color(
                    0xFF0D47A1,
                  ),
                  child: Icon(
                    Icons.how_to_vote,
                    color: Colors.white,
                    size: 38,
                  ),
                ),

                const SizedBox(
                  height: 22,
                ),

                const Text(
                  'Bundestagswahl',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(
                  height: 10,
                ),

                const Text(
                  'Sie haben zwei Stimmen.',
                  style: TextStyle(
                    fontSize: 18,
                  ),
                ),

                const SizedBox(
                  height: 30,
                ),


                // =====================================
                // ERSTSTIMME
                // =====================================

                Container(
                  width: double.infinity,

                  padding: const EdgeInsets.all(
                    18,
                  ),

                  decoration: BoxDecoration(
                    color: const Color(
                      0xFFEAF2FF,
                    ),

                    borderRadius:
                        BorderRadius.circular(
                      16,
                    ),
                  ),

                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,

                    children: [

                      const Row(
                        children: [

                          Icon(
                            Icons.person,
                            color: Color(
                              0xFF0D47A1,
                            ),
                          ),

                          SizedBox(
                            width: 10,
                          ),

                          Text(
                            'Erststimme',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(
                        height: 8,
                      ),

                      const Text(
                        'Mit Ihrer Erststimme wählen Sie einen '
                        'Direktkandidaten aus Ihrem Wahlkreis.',
                      ),

                      const SizedBox(
                        height: 5,
                      ),

                      Align(
                        alignment:
                            Alignment.centerRight,

                        child: TextButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,

                              MaterialPageRoute(
                                builder: (context) {
                                  return const VotingInfoScreen();
                                },
                              ),
                            );
                          },

                          icon: const Icon(
                            Icons.info_outline,
                            size: 18,
                          ),

                          label: const Text(
                            'Mehr erfahren',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(
                  height: 15,
                ),


                // =====================================
                // ZWEITSTIMME
                // =====================================

                Container(
                  width: double.infinity,

                  padding: const EdgeInsets.all(
                    18,
                  ),

                  decoration: BoxDecoration(
                    color: const Color(
                      0xFFEAF2FF,
                    ),

                    borderRadius:
                        BorderRadius.circular(
                      16,
                    ),
                  ),

                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,

                    children: [

                      const Row(
                        children: [

                          Icon(
                            Icons.groups,
                            color: Color(
                              0xFF0D47A1,
                            ),
                          ),

                          SizedBox(
                            width: 10,
                          ),

                          Text(
                            'Zweitstimme',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(
                        height: 8,
                      ),

                      const Text(
                        'Mit Ihrer Zweitstimme wählen Sie eine Partei.',
                      ),

                      const SizedBox(
                        height: 5,
                      ),

                      Align(
                        alignment:
                            Alignment.centerRight,

                        child: TextButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,

                              MaterialPageRoute(
                                builder: (context) {
                                  return const VotingInfoScreen();
                                },
                              ),
                            );
                          },

                          icon: const Icon(
                            Icons.info_outline,
                            size: 18,
                          ),

                          label: const Text(
                            'Mehr erfahren',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(
                  height: 20,
                ),

                Text(
                  'Ausgewählte Partei: '
                  '${widget.partyName}',

                  style: const TextStyle(
                    fontWeight:
                        FontWeight.bold,
                    fontSize: 16,
                  ),
                ),

                const SizedBox(
                  height: 30,
                ),

                SizedBox(
                  width: double.infinity,

                  child: ElevatedButton(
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
                        vertical: 16,
                      ),

                      shape:
                          RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(
                          14,
                        ),
                      ),
                    ),

                    onPressed: () {
                      setState(() {
                        currentStep = 1;
                      });
                    },

                    child: const Text(
                      'Weiter',
                      style: TextStyle(
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }


  // ============================================
  // SCHRITT 2
  // ADRESSE
  // ============================================

  Widget showAddressInput() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),

      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(
            maxWidth: 650,
          ),

          child: Card(
            elevation: 5,

            shape:
                RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(
                24,
              ),
            ),

            child: Padding(
              padding:
                  const EdgeInsets.all(
                28,
              ),

              child: Column(
                children: [

                  const CircleAvatar(
                    radius: 35,
                    backgroundColor:
                        Color(
                      0xFF0D47A1,
                    ),
                    child: Icon(
                      Icons.location_on,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  const Text(
                    'Wahlkreis bestimmen',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 8,
                  ),

                  const Text(
                    'Geben Sie Ihre Adresse ein. '
                    'Damit wird Ihr zuständiger Wahlkreis bestimmt.',
                    textAlign:
                        TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color:
                          Colors.black54,
                    ),
                  ),

                  const SizedBox(
                    height: 28,
                  ),

                  TextField(
                    controller:
                        strasseController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Straße',
                      prefixIcon:
                          Icon(
                        Icons.signpost,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(
                    height: 15,
                  ),

                  TextField(
                    controller:
                        hausnummerController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Hausnummer',
                      prefixIcon:
                          Icon(
                        Icons.home,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(
                    height: 15,
                  ),

                  TextField(
                    controller:
                        plzController,
                    keyboardType:
                        TextInputType.number,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Postleitzahl',
                      prefixIcon:
                          Icon(
                        Icons.pin_drop,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(
                    height: 15,
                  ),

                  TextField(
                    controller:
                        ortController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Ort',
                      prefixIcon:
                          Icon(
                        Icons.location_city,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(
                    height: 25,
                  ),

                  SizedBox(
                    width:
                        double.infinity,

                    child: ElevatedButton(
                      style:
                          ElevatedButton
                              .styleFrom(
                        backgroundColor:
                            const Color(
                          0xFF0D47A1,
                        ),

                        foregroundColor:
                            Colors.white,

                        padding:
                            const EdgeInsets
                                .symmetric(
                          vertical: 16,
                        ),

                        shape:
                            RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius
                                  .circular(
                            14,
                          ),
                        ),
                      ),

                      onPressed:
                          isLoading
                              ? null
                              : findeWahlkreis,

                      child:
                          isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color:
                                        Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Adresse prüfen',
                                  style:
                                      TextStyle(
                                    fontSize: 16,
                                  ),
                                ),
                    ),
                  ),

                  if (wahlkreisName != null)
                    const SizedBox(
                      height: 25,
                    ),

                  if (wahlkreisName != null)
                    Container(
                      width:
                          double.infinity,

                      padding:
                          const EdgeInsets.all(
                        18,
                      ),

                      decoration:
                          BoxDecoration(
                        color:
                            const Color(
                          0xFFE8F5E9,
                        ),

                        borderRadius:
                            BorderRadius.circular(
                          16,
                        ),
                      ),

                      child: Row(
                        children: [

                          const Icon(
                            Icons.check_circle,
                            color:
                                Colors.green,
                            size: 30,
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

                                const Text(
                                  'Ihr Wahlkreis wurde gefunden',
                                  style:
                                      TextStyle(
                                    fontWeight:
                                        FontWeight
                                            .bold,
                                  ),
                                ),

                                const SizedBox(
                                  height: 4,
                                ),

                                Text(
                                  '$wahlkreisNummer - '
                                  '$wahlkreisName',

                                  style:
                                      const TextStyle(
                                    fontSize: 18,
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

                  if (wahlkreisName != null)
                    const SizedBox(
                      height: 20,
                    ),

                  if (wahlkreisName != null)
                    SizedBox(
                      width:
                          double.infinity,

                      child:
                          ElevatedButton.icon(
                        style:
                            ElevatedButton
                                .styleFrom(
                          backgroundColor:
                              const Color(
                            0xFF0D47A1,
                          ),

                          foregroundColor:
                              Colors.white,

                          padding:
                              const EdgeInsets
                                  .symmetric(
                            vertical: 16,
                          ),

                          shape:
                              RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius
                                    .circular(
                              14,
                            ),
                          ),
                        ),

                        onPressed:
                            candidatesLoading
                                ? null
                                : ladeKandidaten,

                        icon:
                            candidatesLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth:
                                          2,
                                      color:
                                          Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons
                                        .arrow_forward,
                                  ),

                        label:
                            const Text(
                          'Weiter zu den Direktkandidaten',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }


  // ============================================
  // SCHRITT 3
  // DIREKTKANDIDATEN / ERSTSTIMME
  // ============================================

  Widget showDirectCandidates() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),

      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(
            maxWidth: 700,
          ),

          child: Column(
            children: [

              Card(
                elevation: 4,

                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(
                    20,
                  ),
                ),

                child: Padding(
                  padding:
                      const EdgeInsets.all(
                    22,
                  ),

                  child: Column(
                    children: [

                      const CircleAvatar(
                        radius: 34,
                        backgroundColor:
                            Color(
                          0xFF0D47A1,
                        ),
                        child: Icon(
                          Icons.person,
                          color:
                              Colors.white,
                          size: 34,
                        ),
                      ),

                      const SizedBox(
                        height: 16,
                      ),

                      const Text(
                        'Erststimme',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      const SizedBox(
                        height: 8,
                      ),

                      const Text(
                        'Wählen Sie einen Direktkandidaten.',
                        textAlign:
                            TextAlign.center,
                        style: TextStyle(
                          color:
                              Colors.black54,
                        ),
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      Container(
                        padding:
                            const EdgeInsets
                                .symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),

                        decoration:
                            BoxDecoration(
                          color:
                              const Color(
                            0xFFEAF2FF,
                          ),

                          borderRadius:
                              BorderRadius
                                  .circular(
                            20,
                          ),
                        ),

                        child: Text(
                          'Ihr Wahlkreis: '
                          '$wahlkreisNummer - '
                          '$wahlkreisName',

                          style:
                              const TextStyle(
                            color:
                                Color(
                              0xFF0D47A1,
                            ),
                            fontWeight:
                                FontWeight
                                    .bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(
                height: 18,
              ),

              if (candidates.isEmpty)
                const Card(
                  child: Padding(
                    padding:
                        EdgeInsets.all(
                      20,
                    ),
                    child: Text(
                      'Für Ihren Wahlkreis wurden keine Direktkandidaten gefunden.',
                    ),
                  ),
                ),

              ...candidates.map(
                (candidate) {

                  String name =
                      candidate['name']
                              ?.toString() ??
                          '';

                  String party =
                      candidate['party']
                              ?.toString() ??
                          '';

                  bool selected =
                      selectedCandidateName ==
                              name &&
                          selectedCandidateParty ==
                              party;

                  return Padding(
                    padding:
                        const EdgeInsets
                            .only(
                      bottom: 12,
                    ),

                    child: Card(
                      elevation:
                          selected
                              ? 5
                              : 2,

                      shape:
                          RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius
                                .circular(
                          18,
                        ),

                        side: BorderSide(
                          color:
                              selected
                                  ? const Color(
                                      0xFF0D47A1,
                                    )
                                  : Colors
                                      .transparent,

                          width:
                              selected
                                  ? 2
                                  : 1,
                        ),
                      ),

                      child: InkWell(
                        borderRadius:
                            BorderRadius
                                .circular(
                          18,
                        ),

                        onTap: () {
                          setState(() {
                            selectedCandidateName =
                                name;

                            selectedCandidateParty =
                                party;
                          });
                        },

                        child: Padding(
                          padding:
                              const EdgeInsets
                                  .all(
                            16,
                          ),

                          child: Row(
                            children: [

                              const CircleAvatar(
                                radius: 25,
                                backgroundColor:
                                    Color(
                                  0xFFEAF2FF,
                                ),
                                child: Icon(
                                  Icons.person,
                                  color:
                                      Color(
                                    0xFF0D47A1,
                                  ),
                                ),
                              ),

                              const SizedBox(
                                width: 16,
                              ),

                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment
                                          .start,

                                  children: [

                                    Text(
                                      name,
                                      style:
                                          const TextStyle(
                                        fontSize: 17,
                                        fontWeight:
                                            FontWeight
                                                .bold,
                                      ),
                                    ),

                                    const SizedBox(
                                      height: 4,
                                    ),

                                    Text(
                                      party,
                                      style:
                                          const TextStyle(
                                        fontSize: 15,
                                        color:
                                            Colors
                                                .black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              Radio<String>(
                                value:
                                    '$name|$party',

                                groupValue:
                                    selectedCandidateName ==
                                            null
                                        ? null
                                        : '$selectedCandidateName|$selectedCandidateParty',

                                activeColor:
                                    const Color(
                                  0xFF0D47A1,
                                ),

                                onChanged:
                                    (value) {
                                  setState(() {
                                    selectedCandidateName =
                                        name;

                                    selectedCandidateParty =
                                        party;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              if (selectedCandidateName != null)
                const SizedBox(
                  height: 10,
                ),

              if (selectedCandidateName != null)
                Container(
                  width:
                      double.infinity,

                  padding:
                      const EdgeInsets.all(
                    16,
                  ),

                  decoration:
                      BoxDecoration(
                    color:
                        const Color(
                      0xFFE8F5E9,
                    ),

                    borderRadius:
                        BorderRadius
                            .circular(
                      16,
                    ),
                  ),

                  child: Row(
                    children: [

                      const Icon(
                        Icons.check_circle,
                        color:
                            Colors.green,
                      ),

                      const SizedBox(
                        width: 12,
                      ),

                      Expanded(
                        child: Text(
                          'Ihre Auswahl: '
                          '$selectedCandidateName '
                          '($selectedCandidateParty)',

                          style:
                              const TextStyle(
                            fontWeight:
                                FontWeight
                                    .bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(
                height: 20,
              ),

              SizedBox(
                width:
                    double.infinity,

                child: ElevatedButton(
                  style:
                      ElevatedButton
                          .styleFrom(
                    backgroundColor:
                        const Color(
                      0xFF0D47A1,
                    ),

                    foregroundColor:
                        Colors.white,

                    padding:
                        const EdgeInsets
                            .symmetric(
                      vertical: 16,
                    ),

                    shape:
                        RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius
                              .circular(
                        14,
                      ),
                    ),
                  ),

                  onPressed:
                      selectedCandidateName ==
                              null
                          ? null
                          : () {
                              ScaffoldMessenger
                                      .of(
                                context,
                              ).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Ihre Erststimme: '
                                    '$selectedCandidateName',
                                  ),
                                ),
                              );

                              // Nächster Schritt:
                              // Zweitstimme
                            },

                  child: const Text(
                    'Weiter',
                    style: TextStyle(
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  // ============================================
  // BUILD
  // ============================================

  @override
  Widget build(
    BuildContext context,
  ) {

    return Scaffold(
      backgroundColor:
          const Color(
        0xFFF4F6FA,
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
          'Bundestagswahl',
        ),
      ),

      body:
          currentStep == 0
              ? showExplanation()
              : currentStep == 1
                  ? showAddressInput()
                  : showDirectCandidates(),
    );
  }
}