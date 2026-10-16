import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'second_vote_screen.dart';
import 'voting_info_screen.dart';

class VoteScreen extends StatefulWidget {
  const VoteScreen({
    super.key,
  });

  @override
  State<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends State<VoteScreen> {
  static const String electionId = 'btw_2025';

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
  String? bundesland;

  // Erststimme
  List<dynamic> candidates = [];

  String? selectedCandidateId;
  String? selectedCandidateName;
  String? selectedCandidateParty;

  // Zweitstimme
  String? selectedSecondVotePartyId;
  String? selectedSecondVoteShortName;
  String? selectedSecondVotePartyName;
  int? selectedSecondVotePosition;

  // Ladezustände
  bool isLoading = false;
  bool candidatesLoading = false;

  // Prüfung der fertigen Auswahl
  bool voteValidationLoading = false;
  bool voteValidated = false;
  String? voteValidationMessage;

  // Tatsächliche Speicherung
  bool voteSubmissionLoading = false;
  bool voteSubmitted = false;
  String? voteSubmissionMessage;

  // OCR-Adresse aus dem Benutzerprofil laden.
  bool _ocrAddressLoading = true;
  bool _ocrAddressLoaded = false;
  String? _ocrAddressMessage;

  @override
  void initState() {
    super.initState();
    _loadOcrAddress();
  }

  Future<void> _loadOcrAddress() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (!mounted) return;
        setState(() {
          _ocrAddressMessage = 'Bitte melden Sie sich an.';
        });
        return;
      }

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final userData = snapshot.data();
      final candidate = userData?['ocrAddressCandidate'];
      if (!mounted) return;

      if (candidate is Map) {
        String readField(String key) =>
            candidate[key]?.toString().trim() ?? '';

        final strasse = readField('strasse');
        final hausnummer = readField('hausnummer');
        final plz = readField('plz');
        final ort = readField('ort');

        if ([strasse, hausnummer, plz, ort]
            .every((value) => value.isNotEmpty)) {
          setState(() {
            strasseController.text = strasse;
            hausnummerController.text = hausnummer;
            plzController.text = plz;
            ortController.text = ort;
            _ocrAddressLoaded = true;
            _ocrAddressMessage =
                'Adresse automatisch aus dem Ausweis übernommen. '
                'Bitte prüfen und mit „Adresse prüfen“ bestätigen.';
          });
        } else {
          setState(() {
            _ocrAddressMessage =
                'Keine vollständige OCR-Adresse vorhanden. '
                'Bitte geben Sie die Adresse manuell ein.';
          });
        }
      } else {
        setState(() {
          _ocrAddressMessage =
              'Keine OCR-Adresse gespeichert. '
              'Bitte geben Sie die Adresse manuell ein.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _ocrAddressMessage =
            'OCR-Adresse konnte nicht geladen werden. '
            'Sie können die Adresse manuell eingeben.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _ocrAddressLoading = false;
        });
      }
    }
  }

  // Wird die Adresse geändert, ist die bisherige Zuordnung ungültig.
  void _onAddressChanged(String _) {
    if (wahlkreisNummer == null && wahlkreisName == null) return;
    setState(() {
      wahlkreisName = null;
      wahlkreisNummer = null;
      bundesland = null;
      candidates = [];
      selectedCandidateId = null;
      selectedCandidateName = null;
      selectedCandidateParty = null;
      selectedSecondVotePartyId = null;
      selectedSecondVoteShortName = null;
      selectedSecondVotePartyName = null;
      selectedSecondVotePosition = null;
      voteValidated = false;
      voteValidationMessage = null;
    });
  }

  // =========================================================
  // WAHLKREIS FINDEN
  // =========================================================

  Future<void> findeWahlkreis() async {
    final strasse = strasseController.text.trim();
    final hausnummer = hausnummerController.text.trim();
    final plz = plzController.text.trim();
    final ort = ortController.text.trim();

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
      bundesland = null;

      candidates = [];

      selectedCandidateId = null;
      selectedCandidateName = null;
      selectedCandidateParty = null;

      selectedSecondVotePartyId = null;
      selectedSecondVoteShortName = null;
      selectedSecondVotePartyName = null;
      selectedSecondVotePosition = null;

      voteValidated = false;
      voteValidationMessage = null;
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

      final data = jsonDecode(response.body);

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

          bundesland =
              data['wahlkreis']['bundesland'];
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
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

  // =========================================================
  // KANDIDATEN LADEN
  // =========================================================

  Future<void> ladeKandidaten() async {
    if (wahlkreisNummer == null) {
      return;
    }

    setState(() {
      candidatesLoading = true;

      voteValidated = false;
      voteValidationMessage = null;
    });

    try {
      final response = await http.get(
        Uri.parse(
          'http://127.0.0.1:5000/candidates/$wahlkreisNummer',
        ),
      );

      final data = jsonDecode(response.body);

      if (!mounted) {
        return;
      }

      if (response.statusCode == 200 &&
          data['success'] == true) {
        final List<dynamic> neueKandidaten =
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

          selectedCandidateId = null;
          selectedCandidateName = null;
          selectedCandidateParty = null;

          currentStep = 2;
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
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

  // =========================================================
  // ZWEITSTIMME ÖFFNEN
  // =========================================================

  Future<void> openSecondVote() async {
    if (selectedCandidateId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte wählen Sie zuerst einen Direktkandidaten aus.',
          ),
        ),
      );

      return;
    }

    if (bundesland == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Das Bundesland konnte nicht bestimmt werden.',
          ),
        ),
      );

      return;
    }

    final result =
        await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) {
          return SecondVoteScreen(
            electionId: electionId,
            bundesland: bundesland!,
          );
        },
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() {
      selectedSecondVotePartyId =
          result['partyId']?.toString();

      selectedSecondVoteShortName =
          result['shortName']?.toString();

      selectedSecondVotePartyName =
          result['name']?.toString();

      selectedSecondVotePosition =
          result['position'] is int
              ? result['position']
              : int.tryParse(
                  result['position']?.toString() ?? '',
                );

      voteValidated = false;
      voteValidationMessage = null;

      currentStep = 3;
    });
  }

  // =========================================================
  // AUSWAHL IM BACKEND PRÜFEN
  // =========================================================

  Future<void> validateCurrentVote() async {
    if (wahlkreisNummer == null ||
        bundesland == null ||
        selectedCandidateId == null ||
        selectedSecondVotePartyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ihre Auswahl ist noch nicht vollständig.',
          ),
        ),
      );

      return;
    }

    setState(() {
      voteValidationLoading = true;
      voteValidated = false;
      voteValidationMessage = null;
    });

    try {
      final response = await http.post(
        Uri.parse(
          'http://127.0.0.1:5000'
          '/elections/$electionId/validate-vote',
        ),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'wahlkreis': wahlkreisNummer,
          'bundesland': bundesland,
          'firstVoteCandidacyId':
              selectedCandidateId,
          'secondVotePartyId':
              selectedSecondVotePartyId,
        }),
      );

      final data = jsonDecode(
        response.body,
      );

      if (!mounted) {
        return;
      }

      if (response.statusCode == 200 &&
          data['success'] == true &&
          data['valid'] == true) {
        setState(() {
          voteValidated = true;

          voteValidationMessage =
              'Ihre Auswahl wurde erfolgreich geprüft.';
        });
      } else {
        setState(() {
          voteValidated = false;

          voteValidationMessage =
              data['message']?.toString() ??
                  'Ihre Auswahl ist ungültig.';
        });
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        voteValidated = false;

        voteValidationMessage =
            'Die Verbindung zum Server ist fehlgeschlagen.';
      });
    }

    if (!mounted) {
      return;
    }

    setState(() {
      voteValidationLoading = false;
    });
  }

  // =========================================================
  // CONTROLLER ENTFERNEN
  // =========================================================

  // =========================================================
  // STIMME ENDGÜLTIG SPEICHERN
  // =========================================================

  Future<void> submitCurrentVote() async {

    if (!voteValidated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte prüfen Sie Ihre Auswahl zuerst.',
          ),
        ),
      );

      return;
    }

    if (wahlkreisNummer == null ||
        bundesland == null ||
        selectedCandidateId == null ||
        selectedSecondVotePartyId == null) {

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ihre Auswahl ist nicht vollständig.',
          ),
        ),
      );

      return;
    }

    final user =
        FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sie müssen angemeldet sein, '
            'um Ihre Stimme abzugeben.',
          ),
        ),
      );

      return;
    }

    setState(() {
      voteSubmissionLoading = true;
      voteSubmissionMessage = null;
    });

    try {

      final token =
          await user.getIdToken();

      if (token == null) {
        throw Exception(
          'Firebase Token fehlt.'
        );
      }

      final response = await http.post(
        Uri.parse(
          'http://127.0.0.1:5000'
          '/elections/$electionId/vote',
        ),

        headers: {
          'Content-Type':
              'application/json',

          'Authorization':
              'Bearer $token',
        },

        body: jsonEncode({
          'wahlkreis':
              wahlkreisNummer,

          'bundesland':
              bundesland,

          'firstVoteCandidacyId':
              selectedCandidateId,

          'secondVotePartyId':
              selectedSecondVotePartyId,
        }),
      );

      final data =
          jsonDecode(response.body);

      if (!mounted) {
        return;
      }

      if (response.statusCode == 200 &&
          data['success'] == true &&
          data['saved'] == true) {

        setState(() {
          voteSubmitted = true;

          voteSubmissionMessage =
              data['message']?.toString() ??
                  'Ihre Stimme wurde '
                  'erfolgreich gespeichert.';

          currentStep = 4;
        });

      } else {

        setState(() {
          voteSubmissionMessage =
              data['message']?.toString() ??
                  'Die Stimme konnte '
                  'nicht gespeichert werden.';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              voteSubmissionMessage!,
            ),
          ),
        );
      }

    } catch (e) {

      if (!mounted) {
        return;
      }

      setState(() {
        voteSubmissionMessage =
            'Die Verbindung zum Server '
            'ist fehlgeschlagen.';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Die Stimme konnte nicht '
            'gespeichert werden.',
          ),
        ),
      );
    }

    if (!mounted) {
      return;
    }

    setState(() {
      voteSubmissionLoading = false;
    });
  }


  @override
  void dispose() {
    strasseController.dispose();
    hausnummerController.dispose();
    plzController.dispose();
    ortController.dispose();

    super.dispose();
  }

  // =========================================================
  // SCHRITT 1
  // ERKLÄRUNG
  // =========================================================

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

                const SizedBox(height: 20),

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
                          const EdgeInsets.symmetric(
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

  // =========================================================
  // SCHRITT 2
  // ADRESSE
  // =========================================================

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

                   if (_ocrAddressLoading) ...[
                     const CircularProgressIndicator(),
                     const SizedBox(height: 14),
                     const Text('OCR-Adresse wird geladen ...'),
                     const SizedBox(height: 20),
                   ] else if (_ocrAddressMessage != null) ...[
                     Row(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                         Icon(
                           _ocrAddressLoaded
                               ? Icons.info_outline
                               : Icons.edit_location_alt_outlined,
                           color: const Color(0xFF0D47A1),
                         ),
                         const SizedBox(width: 10),
                         Expanded(child: Text(_ocrAddressMessage!)),
                       ],
                     ),
                     const SizedBox(height: 20),
                   ],

                  TextField(
                    controller:
                        strasseController,
                     onChanged: _onAddressChanged,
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
                     onChanged: _onAddressChanged,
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
                     onChanged: _onAddressChanged,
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
                     onChanged: _onAddressChanged,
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

                                if (bundesland != null)
                                  const SizedBox(
                                    height: 4,
                                  ),

                                if (bundesland != null)
                                  Text(
                                    bundesland!,
                                    style:
                                        const TextStyle(
                                      fontSize: 15,
                                      color:
                                          Colors.black54,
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
                                      strokeWidth: 2,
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

  // =========================================================
  // SCHRITT 3
  // ERSTSTIMME
  // =========================================================

  Widget showDirectCandidates() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 760,
          ),
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.stretch,
            children: [

              // =====================================
              // KOPFBEREICH
              // =====================================

              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(24),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.all(26),
                  child: Column(
                    children: [

                      const CircleAvatar(
                        radius: 36,
                        backgroundColor:
                            Color(0xFF0D47A1),
                        child: Icon(
                          Icons.person_search,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),

                      const SizedBox(
                        height: 18,
                      ),

                      const Text(
                        'Erststimme',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      const SizedBox(
                        height: 8,
                      ),

                      const Text(
                        'Wählen Sie eine Direktkandidatin '
                        'oder einen Direktkandidaten '
                        'aus Ihrem Wahlkreis.',
                        textAlign:
                            TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color:
                              Colors.black54,
                          height: 1.4,
                        ),
                      ),

                      const SizedBox(
                        height: 18,
                      ),

                      Container(
                        padding:
                            const EdgeInsets
                                .symmetric(
                          horizontal: 16,
                          vertical: 10,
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
                          '$wahlkreisNummer – '
                          '$wahlkreisName'
                          '${bundesland != null ? ' • $bundesland' : ''}',
                          textAlign:
                              TextAlign.center,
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
                        height: 12,
                      ),

                      Text(
                        '${candidates.length} '
                        'Direktkandidierende',
                        style:
                            const TextStyle(
                          color:
                              Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(
                height: 22,
              ),

              const Text(
                'Direktkandidierende',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight:
                      FontWeight.bold,
                ),
              ),

              const SizedBox(
                height: 6,
              ),

              const Text(
                'Wählen Sie genau eine Person aus.',
                style: TextStyle(
                  color:
                      Colors.black54,
                ),
              ),

              const SizedBox(
                height: 16,
              ),

              ...candidates
                  .asMap()
                  .entries
                  .map(
                (entry) {

                  final candidate =
                      entry.value;

                  final candidateId =
                      candidate[
                                  'candidacyId']
                              ?.toString() ??
                          '';

                  final name =
                      candidate['name']
                              ?.toString() ??
                          '';

                  final party =
                      candidate['party']
                              ?.toString() ??
                          '';

                  final selected =
                      selectedCandidateId ==
                          candidateId;

                  return Padding(
                    padding:
                        const EdgeInsets
                            .only(
                      bottom: 12,
                    ),
                    child: Material(
                      color:
                          selected
                              ? const Color(
                                  0xFFEAF2FF,
                                )
                              : Colors.white,
                      elevation:
                          selected ? 4 : 2,
                      borderRadius:
                          BorderRadius
                              .circular(
                        18,
                      ),
                      child: InkWell(
                        borderRadius:
                            BorderRadius
                                .circular(
                          18,
                        ),
                        onTap: () {
                          setState(() {
                            selectedCandidateId =
                                candidateId;

                            selectedCandidateName =
                                name;

                            selectedCandidateParty =
                                party;

                            voteValidated = false;

                            voteValidationMessage =
                                null;
                          });
                        },
                        child: Container(
                          padding:
                              const EdgeInsets
                                  .all(
                            16,
                          ),
                          decoration:
                              BoxDecoration(
                            borderRadius:
                                BorderRadius
                                    .circular(
                              18,
                            ),
                            border:
                                Border.all(
                              color:
                                  selected
                                      ? const Color(
                                          0xFF0D47A1,
                                        )
                                      : const Color(
                                          0xFFE0E4EA,
                                        ),
                              width:
                                  selected
                                      ? 2
                                      : 1,
                            ),
                          ),
                          child: Row(
                            children: [

                              CircleAvatar(
                                radius: 25,
                                backgroundColor:
                                    selected
                                        ? const Color(
                                            0xFF0D47A1,
                                          )
                                        : const Color(
                                            0xFFEAF2FF,
                                          ),
                                child: Icon(
                                  Icons.person,
                                  color:
                                      selected
                                          ? Colors
                                              .white
                                          : const Color(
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
                                      height: 5,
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

                                    const SizedBox(
                                      height: 3,
                                    ),

                                    const Text(
                                      'Direktkandidatur',
                                      style:
                                          TextStyle(
                                        fontSize: 12,
                                        color:
                                            Colors
                                                .black45,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              Radio<String>(
                                value:
                                    candidateId,
                                groupValue:
                                    selectedCandidateId,
                                activeColor:
                                    const Color(
                                  0xFF0D47A1,
                                ),
                                onChanged:
                                    (value) {
                                  setState(() {
                                    selectedCandidateId =
                                        candidateId;

                                    selectedCandidateName =
                                        name;

                                    selectedCandidateParty =
                                        party;

                                    voteValidated =
                                        false;

                                    voteValidationMessage =
                                        null;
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
                  height: 6,
                ),

              if (selectedCandidateName != null)
                Container(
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
                          'Ausgewählt: '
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
                height: 22,
              ),

              SizedBox(
                height: 54,
                child:
                    ElevatedButton.icon(
                  onPressed:
                      selectedCandidateId ==
                              null
                          ? null
                          : openSecondVote,
                  icon: const Icon(
                    Icons.arrow_forward,
                  ),
                  label: const Text(
                    'Weiter zur Zweitstimme',
                    style:
                        TextStyle(
                      fontSize: 16,
                    ),
                  ),
                  style:
                      ElevatedButton
                          .styleFrom(
                    backgroundColor:
                        const Color(
                      0xFF0D47A1,
                    ),
                    foregroundColor:
                        Colors.white,
                    shape:
                        RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius
                              .circular(
                        14,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(
                height: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }


  // ============================================
  // SCHRITT 4
  // ZUSAMMENFASSUNG
  // ============================================

  Widget showSummary() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(
            maxWidth: 700,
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
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Center(
                    child: CircleAvatar(
                      radius: 36,
                      backgroundColor:
                          Color(
                        0xFF0D47A1,
                      ),
                      child: Icon(
                        Icons.fact_check,
                        color:
                            Colors.white,
                        size: 35,
                      ),
                    ),
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  const Center(
                    child: Text(
                      'Ihre Auswahl',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),
                  ),

                  const SizedBox(
                    height: 24,
                  ),

                  Text(
                    'Wahlkreis: '
                    '$wahlkreisNummer - '
                    '$wahlkreisName',
                    style:
                        const TextStyle(
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 6,
                  ),

                  Text(
                    'Bundesland: '
                    '$bundesland',
                  ),

                  const Divider(
                    height: 32,
                  ),

                  const Text(
                    'Erststimme',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 8,
                  ),

                  Text(
                    '$selectedCandidateName '
                    '($selectedCandidateParty)',
                  ),

                  const SizedBox(
                    height: 4,
                  ),

                  Text(
                    'Kandidatur-ID: '
                    '$selectedCandidateId',
                    style:
                        const TextStyle(
                      color:
                          Colors.black54,
                    ),
                  ),

                  const Divider(
                    height: 32,
                  ),

                  const Text(
                    'Zweitstimme',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 8,
                  ),

                  Text(
                    '$selectedSecondVoteShortName',
                    style:
                        const TextStyle(
                      fontSize: 17,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 4,
                  ),

                  Text(
                    '$selectedSecondVotePartyName',
                  ),

                  const SizedBox(
                    height: 4,
                  ),

                  Text(
                    'Listenplatz: '
                    '$selectedSecondVotePosition',
                    style:
                        const TextStyle(
                      color:
                          Colors.black54,
                    ),
                  ),

                  const SizedBox(
                    height: 4,
                  ),

                  Text(
                    'Partei-ID: '
                    '$selectedSecondVotePartyId',
                    style:
                        const TextStyle(
                      color:
                          Colors.black54,
                    ),
                  ),

                  const SizedBox(
                    height: 28,
                  ),

                  if (voteValidationMessage != null)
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
                            voteValidated
                                ? const Color(
                                    0xFFE8F5E9,
                                  )
                                : const Color(
                                    0xFFFFEBEE,
                                  ),
                        borderRadius:
                            BorderRadius.circular(
                          14,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            voteValidated
                                ? Icons
                                    .check_circle
                                : Icons
                                    .error_outline,
                            color:
                                voteValidated
                                    ? Colors.green
                                    : Colors.red,
                          ),

                          const SizedBox(
                            width: 12,
                          ),

                          Expanded(
                            child: Text(
                              voteValidationMessage!,
                              style:
                                  const TextStyle(
                                fontWeight:
                                    FontWeight
                                        .w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (voteValidationMessage != null)
                    const SizedBox(
                      height: 20,
                    ),

                  SizedBox(
                    width:
                        double.infinity,
                    child:
                        ElevatedButton.icon(
                      onPressed:
                          voteValidationLoading ||
                                  voteSubmissionLoading
                              ? null
                              : voteValidated
                                  ? submitCurrentVote
                                  : validateCurrentVote,

                      icon:
                          voteValidationLoading ||
                                  voteSubmissionLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color:
                                        Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.verified,
                                ),

                      label: Text(
                        voteSubmissionLoading
                            ? 'Stimme wird gespeichert ...'
                            : voteValidationLoading
                                ? 'Auswahl wird geprüft ...'
                                : voteValidated
                                    ? 'Stimme abgeben'
                                    : 'Auswahl prüfen',
                      ),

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
                      ),
                    ),
                  ),

                  const SizedBox(
                    height: 16,
                  ),

                  SizedBox(
                    width:
                        double.infinity,
                    child:
                        OutlinedButton.icon(
                      onPressed: () {
                        setState(() {
                          voteValidated = false;
                          voteValidationMessage = null;

                          currentStep = 2;
                        });
                      },
                      icon: const Icon(
                        Icons.arrow_back,
                      ),
                      label: const Text(
                        'Auswahl ändern',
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

  // =========================================================
  // SCHRITT 5
  // ERFOLGREICH ABGESTIMMT
  // =========================================================

  Widget showVoteSuccess() {

    return Center(
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.all(20),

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
                32,
              ),

              child: Column(
                children: [

                  const CircleAvatar(
                    radius: 42,
                    backgroundColor:
                        Colors.green,

                    child: Icon(
                      Icons.check,
                      color:
                          Colors.white,
                      size: 44,
                    ),
                  ),

                  const SizedBox(
                    height: 24,
                  ),

                  const Text(
                    'Stimme abgegeben',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 14,
                  ),

                  Text(
                    voteSubmissionMessage ??
                        'Ihre Stimme wurde '
                        'erfolgreich gespeichert.',

                    textAlign:
                        TextAlign.center,

                    style:
                        const TextStyle(
                      fontSize: 17,
                    ),
                  ),

                  const SizedBox(
                    height: 18,
                  ),

                  const Text(
                    'Eine weitere Stimmabgabe '
                    'für diese Wahl ist mit '
                    'diesem Konto nicht möglich.',

                    textAlign:
                        TextAlign.center,

                    style:
                        TextStyle(
                      color:
                          Colors.black54,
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


  // =========================================================
  // BUILD
  // =========================================================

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
                  : currentStep == 2
                      ? showDirectCandidates()
                      : currentStep == 3
                          ? showSummary()
                          : showVoteSuccess(),
    );
  }
}