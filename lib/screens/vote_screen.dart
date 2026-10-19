import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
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

  String tr(String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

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
  bool addressValidationAttempted = false;
  String? addressErrorMessage;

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

  // =========================================================
  // WAHLKREIS FINDEN
  // =========================================================

  void onAddressChanged(String _) {
    if (addressValidationAttempted || addressErrorMessage != null) {
      setState(() {
        addressErrorMessage = null;
      });
    }
  }

  Future<void> findeWahlkreis() async {
    if (isLoading || candidatesLoading) return;
    final strasse = strasseController.text.trim();
    final hausnummer = hausnummerController.text.trim();
    final plz = plzController.text.trim();
    final ort = ortController.text.trim();

    if (strasse.isEmpty || hausnummer.isEmpty || plz.isEmpty || ort.isEmpty) {
      setState(() {
        addressValidationAttempted = true;
        addressErrorMessage = tr('Bitte füllen Sie alle rot markierten Felder aus.', 'Please fill in all fields marked in red.', 'يرجى ملء جميع الحقول المحددة باللون الأحمر.');
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      addressValidationAttempted = false;
      addressErrorMessage = null;
    });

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
        await ladeKandidaten();
      } else {
        setState(() {
          addressErrorMessage = data['message']?.toString() ??
              tr('Ihr Wahlkreis konnte nicht gefunden werden.', 'Your constituency could not be found.', 'تعذر العثور على دائرتك الانتخابية.');
        });
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        addressErrorMessage = tr('Die Verbindung zum Server ist fehlgeschlagen.', 'Could not connect to the server.', 'تعذر الاتصال بالخادم.');
      });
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
            SnackBar(
              content: Text(
                tr('Für Ihren Wahlkreis wurden keine Direktkandidaten gefunden.', 'No direct candidates were found for your constituency.', 'لم يتم العثور على مرشحين مباشرين لدائرتك الانتخابية.'),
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
                  tr('Die Direktkandidaten konnten nicht geladen werden.', 'The direct candidates could not be loaded.', 'تعذر تحميل المرشحين المباشرين.'),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Die Verbindung zum Server ist fehlgeschlagen.', 'Could not connect to the server.', 'تعذر الاتصال بالخادم.'),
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
        SnackBar(
          content: Text(
            tr('Bitte wählen Sie zuerst einen Direktkandidaten aus.', 'Please select a direct candidate first.', 'يرجى اختيار مرشح مباشر أولاً.'),
          ),
        ),
      );

      return;
    }

    if (bundesland == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Das Bundesland konnte nicht bestimmt werden.', 'The federal state could not be determined.', 'تعذر تحديد الولاية الاتحادية.'),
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

    // Auswahl beim Öffnen der Zusammenfassung automatisch prüfen.
    await validateCurrentVote();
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
        SnackBar(
          content: Text(
            tr('Ihre Auswahl ist noch nicht vollständig.', 'Your selection is not complete yet.', 'اختياراتك لم تكتمل بعد.'),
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

          voteValidationMessage = null;
        });
      } else {
        setState(() {
          voteValidated = false;

          voteValidationMessage =
              data['message']?.toString() ??
                  tr('Ihre Auswahl ist ungültig.', 'Your selection is invalid.', 'اختياراتك غير صالحة.');
        });
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        voteValidated = false;

        voteValidationMessage =
            tr('Die Verbindung zum Server ist fehlgeschlagen.', 'Could not connect to the server.', 'تعذر الاتصال بالخادم.');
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
        SnackBar(
          content: Text(
            tr('Bitte prüfen Sie Ihre Auswahl zuerst.', 'Please validate your selection first.', 'يرجى التحقق من اختياراتك أولاً.'),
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
        SnackBar(
          content: Text(
            tr('Ihre Auswahl ist nicht vollständig.', 'Your selection is incomplete.', 'اختياراتك غير مكتملة.'),
          ),
        ),
      );

      return;
    }

    final user =
        FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Sie müssen angemeldet sein, um Ihre Stimme abzugeben.', 'You must be signed in to cast your vote.', 'يجب تسجيل الدخول للإدلاء بصوتك.'),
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
          tr('Firebase Token fehlt.', 'Firebase token is missing.', 'رمز مصادقة Firebase مفقود.')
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
                  tr('Ihre Stimme wurde erfolgreich gespeichert.', 'Your vote has been saved successfully.', 'تم حفظ صوتك بنجاح.');

          currentStep = 4;
        });

      } else {

        setState(() {
          voteSubmissionMessage =
              data['message']?.toString() ??
                  tr('Die Stimme konnte nicht gespeichert werden.', 'Your vote could not be saved.', 'تعذر حفظ صوتك.');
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
            tr('Die Verbindung zum Server ist fehlgeschlagen.', 'Could not connect to the server.', 'تعذر الاتصال بالخادم.');
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Die Stimme konnte nicht gespeichert werden.', 'Your vote could not be saved.', 'تعذر حفظ صوتك.'),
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
        padding: EdgeInsets.all(20),
        child: Card(
          elevation: 5,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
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

                SizedBox(
                  height: 22,
                ),

                Text(
                  tr('Bundestagswahl', 'German federal election', 'انتخابات البوندستاغ'),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                SizedBox(
                  height: 10,
                ),

                Text(
                  tr('Sie haben zwei Stimmen.', 'You have two votes.', 'لديك صوتان.'),
                  style: TextStyle(
                    fontSize: 18,
                  ),
                ),

                SizedBox(
                  height: 30,
                ),

                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(
                    18,
                  ),
                  decoration: BoxDecoration(
                    color: Color(
                      0xFF243A5A,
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
                      Row(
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
                            tr('Erststimme', 'First vote', 'الصوت الأول'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      SizedBox(
                        height: 8,
                      ),

                      Text(
                        tr('Mit Ihrer Erststimme wählen Sie einen Direktkandidaten aus Ihrem Wahlkreis.', 'With your first vote, you choose a direct candidate from your constituency.', 'بصوتك الأول تختار مرشحًا مباشرًا من دائرتك الانتخابية.'),
                      ),

                      SizedBox(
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
                                  return VotingInfoScreen();
                                },
                              ),
                            );
                          },
                          icon: Icon(
                            Icons.info_outline,
                            size: 18,
                          ),
                          label: Text(
                            tr('Mehr erfahren', 'Learn more', 'معرفة المزيد'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(
                  height: 15,
                ),

                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(
                    18,
                  ),
                  decoration: BoxDecoration(
                    color: Color(
                      0xFF243A5A,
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
                      Row(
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
                            tr('Zweitstimme', 'Second vote', 'الصوت الثاني'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      SizedBox(
                        height: 8,
                      ),

                      Text(
                        tr('Mit Ihrer Zweitstimme wählen Sie eine Partei.', 'With your second vote, you choose a political party.', 'بصوتك الثاني تختار حزبًا سياسيًا.'),
                      ),

                      SizedBox(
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
                                  return VotingInfoScreen();
                                },
                              ),
                            );
                          },
                          icon: Icon(
                            Icons.info_outline,
                            size: 18,
                          ),
                          label: Text(
                            tr('Mehr erfahren', 'Learn more', 'معرفة المزيد'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(
                  height: 20,
                ),

                SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style:
                        ElevatedButton.styleFrom(
                      backgroundColor:
                          Color(
                        0xFF0D47A1,
                      ),
                      foregroundColor:
                          Colors.white,
                      padding:
                          EdgeInsets.symmetric(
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
                    child: Text(
                      tr('Weiter', 'Continue', 'متابعة'),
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
      padding: EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(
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
                  EdgeInsets.all(
                28,
              ),
              child: Column(
                children: [
                  CircleAvatar(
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

                  SizedBox(
                    height: 20,
                  ),

                  Text(
                    tr('Wahlkreis bestimmen', 'Find your constituency', 'تحديد الدائرة الانتخابية'),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  SizedBox(
                    height: 8,
                  ),

                  Text(
                    tr('Geben Sie Ihre Adresse ein. Damit wird Ihr zuständiger Wahlkreis bestimmt.', 'Enter your address to determine your constituency.', 'أدخل عنوانك لتحديد دائرتك الانتخابية المختصة.'),
                    textAlign:
                        TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color:
                          Color(0xFFABBAD0),
                    ),
                  ),

                  SizedBox(
                    height: 28,
                  ),

                  TextField(
                    controller:
                        strasseController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => findeWahlkreis(),
                    onChanged: onAddressChanged,
                    decoration:
                        InputDecoration(
                      errorText: addressValidationAttempted &&
                              strasseController.text.trim().isEmpty
                          ? tr('Bitte Straße eingeben', 'Please enter a street', 'يرجى إدخال اسم الشارع')
                          : null,
                      labelText:
                          tr('Straße', 'Street', 'الشارع'),
                      prefixIcon:
                          Icon(
                        Icons.signpost,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  SizedBox(
                    height: 15,
                  ),

                  TextField(
                    controller:
                        hausnummerController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => findeWahlkreis(),
                    onChanged: onAddressChanged,
                    decoration:
                        InputDecoration(
                      errorText: addressValidationAttempted &&
                              hausnummerController.text.trim().isEmpty
                          ? tr('Bitte Hausnummer eingeben', 'Please enter a house number', 'يرجى إدخال رقم المنزل')
                          : null,
                      labelText:
                          tr('Hausnummer', 'House number', 'رقم المنزل'),
                      prefixIcon:
                          Icon(
                        Icons.home,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  SizedBox(
                    height: 15,
                  ),

                  TextField(
                    controller:
                        plzController,
                    keyboardType:
                        TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => findeWahlkreis(),
                    onChanged: onAddressChanged,
                    decoration:
                        InputDecoration(
                      errorText: addressValidationAttempted &&
                              plzController.text.trim().isEmpty
                          ? tr('Bitte Postleitzahl eingeben', 'Please enter a postal code', 'يرجى إدخال الرمز البريدي')
                          : null,
                      labelText:
                          tr('Postleitzahl', 'Postal code', 'الرمز البريدي'),
                      prefixIcon:
                          Icon(
                        Icons.pin_drop,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  SizedBox(
                    height: 15,
                  ),

                  TextField(
                    controller:
                        ortController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => findeWahlkreis(),
                    onChanged: onAddressChanged,
                    decoration:
                        InputDecoration(
                      errorText: addressValidationAttempted &&
                              ortController.text.trim().isEmpty
                          ? tr('Bitte Ort eingeben', 'Please enter a city', 'يرجى إدخال المدينة')
                          : null,
                      labelText:
                          tr('Ort', 'City', 'المدينة'),
                      prefixIcon:
                          Icon(
                        Icons.location_city,
                      ),
                      border:
                          OutlineInputBorder(),
                    ),
                  ),

                  if (addressErrorMessage != null) ...[
                    SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Color(0xFF47283A),
                        border: Border.all(color: Color(0xFFEF5350)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline, color: Color(0xFFFF8A80)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              addressErrorMessage!,
                              style: TextStyle(color: Color(0xFFFFCDD2)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  SizedBox(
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
                            Color(
                          0xFF0D47A1,
                        ),
                        foregroundColor:
                            Colors.white,
                        padding:
                            EdgeInsets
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
                              ? SizedBox(
                                  width: 22,
                                  height: 22,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color:
                                        Colors.white,
                                  ),
                                )
                              : Text(
                                  tr('Adresse prüfen', 'Check address', 'التحقق من العنوان'),
                                  style:
                                      TextStyle(
                                    fontSize: 16,
                                  ),
                                ),
                    ),
                  ),

                  if (wahlkreisName != null)
                    SizedBox(
                      height: 25,
                    ),

                  if (wahlkreisName != null)
                    Container(
                      width:
                          double.infinity,
                      padding:
                          EdgeInsets.all(
                        18,
                      ),
                      decoration:
                          BoxDecoration(
                        color:
                            Color(
                          0xFF153F3B,
                        ),
                        borderRadius:
                            BorderRadius.circular(
                          16,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color:
                                Colors.green,
                            size: 30,
                          ),

                          SizedBox(
                            width: 14,
                          ),

                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment
                                      .start,
                              children: [
                                Text(
                                  tr('Ihr Wahlkreis wurde gefunden', 'Your constituency was found', 'تم العثور على دائرتك الانتخابية'),
                                  style:
                                      TextStyle(
                                    fontWeight:
                                        FontWeight
                                            .bold,
                                  ),
                                ),

                                SizedBox(
                                  height: 4,
                                ),

                                Text(
                                  '$wahlkreisNummer - '
                                  '$wahlkreisName',
                                  style:
                                      TextStyle(
                                    fontSize: 18,
                                    fontWeight:
                                        FontWeight
                                            .bold,
                                  ),
                                ),

                                if (bundesland != null)
                                  SizedBox(
                                    height: 4,
                                  ),

                                if (bundesland != null)
                                  Text(
                                    bundesland!,
                                    style:
                                        TextStyle(
                                      fontSize: 15,
                                      color:
                                          Color(0xFFABBAD0),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (wahlkreisName != null)
                    SizedBox(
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
                              Color(
                            0xFF0D47A1,
                          ),
                          foregroundColor:
                              Colors.white,
                          padding:
                              EdgeInsets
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
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color:
                                          Colors.white,
                                    ),
                                  )
                                : Icon(
                                    Icons
                                        .arrow_forward,
                                  ),
                        label:
                            Text(
                          tr('Weiter zu den Direktkandidaten', 'Continue to direct candidates', 'المتابعة إلى المرشحين المباشرين'),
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
      padding: EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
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
                color: Color(0xFF18273F),
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(24),
                ),
                child: Padding(
                  padding:
                      EdgeInsets.all(26),
                  child: Column(
                    children: [

                      CircleAvatar(
                        radius: 36,
                        backgroundColor:
                            Color(0xFF0D47A1),
                        child: Icon(
                          Icons.person_search,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),

                      SizedBox(
                        height: 18,
                      ),

                      Text(
                        tr('Erststimme', 'First vote', 'الصوت الأول'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      SizedBox(
                        height: 8,
                      ),

                      Text(
                        tr('Wählen Sie eine Direktkandidatin oder einen Direktkandidaten aus Ihrem Wahlkreis.', 'Choose a direct candidate from your constituency.', 'اختر مرشحة أو مرشحًا مباشرًا من دائرتك الانتخابية.'),
                        textAlign:
                            TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color:
                              Color(0xFFB7C6DD),
                          height: 1.4,
                        ),
                      ),

                      SizedBox(
                        height: 18,
                      ),

                      Container(
                        padding:
                            EdgeInsets
                                .symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration:
                            BoxDecoration(
                          color:
                              Color(
                            0xFF243A5A,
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
                              TextStyle(
                            color:
                                Color(
                              0xFF93C5FD,
                            ),
                            fontWeight:
                                FontWeight.bold,
                          ),
                        ),
                      ),

                      SizedBox(
                        height: 12,
                      ),

                      Text(
                        tr('${candidates.length} Direktkandidierende', '${candidates.length} direct candidates', 'عدد المرشحين المباشرين: ${candidates.length}'),
                        style:
                            TextStyle(
                          color:
                              Color(0xFFB7C6DD),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SizedBox(
                height: 22,
              ),

              Text(
                tr('Direktkandidierende', 'Direct candidates', 'المرشحون المباشرون'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight:
                      FontWeight.bold,
                ),
              ),

              SizedBox(
                height: 6,
              ),

              Text(
                tr('Wählen Sie genau eine Person aus.', 'Select exactly one person.', 'اختر شخصًا واحدًا فقط.'),
                style: TextStyle(
                  color:
                      Color(0xFFB7C6DD),
                ),
              ),

              SizedBox(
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
                        EdgeInsets
                            .only(
                      bottom: 12,
                    ),
                    child: Material(
                      color:
                          selected
                              ? Color(
                                  0xFF203C62,
                                )
                              : Color(0xFF18273F),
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
                              EdgeInsets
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
                                      ? Color(
                                          0xFF0D47A1,
                                        )
                                      : Color(
                                          0xFF34445E,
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
                                        ? Color(
                                            0xFF0D47A1,
                                          )
                                        : Color(
                                            0xFF243A5A,
                                          ),
                                child: Icon(
                                  Icons.person,
                                  color:
                                      selected
                                          ? Colors
                                              .white
                                          : Color(
                                              0xFF93C5FD,
                                            ),
                                ),
                              ),

                              SizedBox(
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
                                          TextStyle(
                                        fontSize: 17,
                                        color: Colors.white,
                                        fontWeight:
                                            FontWeight
                                                .bold,
                                      ),
                                    ),

                                    SizedBox(
                                      height: 5,
                                    ),

                                    Text(
                                      party,
                                      style:
                                          TextStyle(
                                        fontSize: 15,
                                        color:
                                            Color(0xFFB7C6DD),
                                      ),
                                    ),

                                    SizedBox(
                                      height: 3,
                                    ),

                                    Text(
                                      tr('Direktkandidatur', 'Direct candidacy', 'ترشح مباشر'),
                                      style:
                                          TextStyle(
                                        fontSize: 12,
                                        color:
                                            Color(0xFF93A8C5),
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
                                    Color(
                                  0xFF60A5FA,
                                ),
                                fillColor: WidgetStateProperty.all(
                                  Color(0xFF93C5FD),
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
                SizedBox(
                  height: 6,
                ),

              if (selectedCandidateName != null)
                Container(
                  padding:
                      EdgeInsets.all(
                    16,
                  ),
                  decoration:
                      BoxDecoration(
                    color:
                        Color(
                      0xFF153F3B,
                    ),
                    borderRadius:
                        BorderRadius
                            .circular(
                      16,
                    ),
                  ),
                  child: Row(
                    children: [

                      Icon(
                        Icons.check_circle,
                        color:
                            Colors.green,
                      ),

                      SizedBox(
                        width: 12,
                      ),

                      Expanded(
                        child: Text(
                          tr('Ausgewählt: $selectedCandidateName ($selectedCandidateParty)', 'Selected: $selectedCandidateName ($selectedCandidateParty)', 'المحدد: $selectedCandidateName ($selectedCandidateParty)'),
                          style:
                              TextStyle(
                            fontWeight:
                                FontWeight
                                    .bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              SizedBox(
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
                  icon: Icon(
                    Icons.arrow_forward,
                  ),
                  label: Text(
                    tr('Weiter zur Zweitstimme', 'Continue to second vote', 'المتابعة إلى الصوت الثاني'),
                    style:
                        TextStyle(
                      fontSize: 16,
                    ),
                  ),
                  style:
                      ElevatedButton
                          .styleFrom(
                    backgroundColor:
                        Color(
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

              SizedBox(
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
      padding: EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(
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
                  EdgeInsets.all(
                28,
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Center(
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

                  SizedBox(
                    height: 20,
                  ),

                  Center(
                    child: Text(
                      tr('Ihre Auswahl', 'Your selection', 'اختياراتك'),
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),
                  ),

                  SizedBox(
                    height: 24,
                  ),

                  Text(
                    tr('Wahlkreis: $wahlkreisNummer - $wahlkreisName', 'Constituency: $wahlkreisNummer - $wahlkreisName', 'الدائرة الانتخابية: $wahlkreisNummer - $wahlkreisName'),
                    style:
                        TextStyle(
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  SizedBox(
                    height: 6,
                  ),

                  Text(
                    tr('Bundesland: $bundesland', 'Federal state: $bundesland', 'الولاية الاتحادية: $bundesland'),
                  ),

                  Divider(
                    height: 32,
                  ),

                  Text(
                    tr('Erststimme', 'First vote', 'الصوت الأول'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  SizedBox(
                    height: 8,
                  ),

                  Text(
                    '$selectedCandidateName '
                    '($selectedCandidateParty)',
                  ),

                  SizedBox(
                    height: 4,
                  ),

                  Text(
                    tr('Kandidatur-ID: $selectedCandidateId', 'Candidacy ID: $selectedCandidateId', 'معرّف الترشح: $selectedCandidateId'),
                    style:
                        TextStyle(
                      color:
                          Color(0xFFABBAD0),
                    ),
                  ),

                  Divider(
                    height: 32,
                  ),

                  Text(
                    tr('Zweitstimme', 'Second vote', 'الصوت الثاني'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  SizedBox(
                    height: 8,
                  ),

                  Text(
                    '$selectedSecondVoteShortName',
                    style:
                        TextStyle(
                      fontSize: 17,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  SizedBox(
                    height: 4,
                  ),

                  Text(
                    '$selectedSecondVotePartyName',
                  ),

                  SizedBox(
                    height: 4,
                  ),

                  Text(
                    tr('Listenplatz: $selectedSecondVotePosition', 'List position: $selectedSecondVotePosition', 'ترتيب القائمة: $selectedSecondVotePosition'),
                    style:
                        TextStyle(
                      color:
                          Color(0xFFABBAD0),
                    ),
                  ),

                  SizedBox(
                    height: 4,
                  ),

                  Text(
                    tr('Partei-ID: $selectedSecondVotePartyId', 'Party ID: $selectedSecondVotePartyId', 'معرّف الحزب: $selectedSecondVotePartyId'),
                    style:
                        TextStyle(
                      color:
                          Color(0xFFABBAD0),
                    ),
                  ),

                  SizedBox(
                    height: 28,
                  ),

                  if (voteValidationMessage != null)
                    Container(
                      width:
                          double.infinity,
                      padding:
                          EdgeInsets.all(
                        16,
                      ),
                      decoration:
                          BoxDecoration(
                        color:
                            voteValidated
                                ? Color(
                                    0xFF153F3B,
                                  )
                                : Color(
                                    0xFF47283A,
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

                          SizedBox(
                            width: 12,
                          ),

                          Expanded(
                            child: Text(
                              voteValidationMessage!,
                              style:
                                  TextStyle(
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
                    SizedBox(
                      height: 20,
                    ),

                  SizedBox(
                    width:
                        double.infinity,
                    child:
                        ElevatedButton.icon(
                      onPressed:
                          voteValidationLoading ||
                                  voteSubmissionLoading ||
                                  !voteValidated
                              ? null
                              : submitCurrentVote,

                      icon:
                          voteValidationLoading ||
                                  voteSubmissionLoading
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color:
                                        Colors.white,
                                  ),
                                )
                              : Icon(
                                  Icons.verified,
                                ),

                      label: Text(
                        voteSubmissionLoading
                            ? tr('Stimme wird gespeichert ...', 'Saving your vote ...', 'جارٍ حفظ صوتك ...')
                            : voteValidationLoading
                                ? tr('Auswahl wird geprüft ...', 'Validating selection ...', 'جارٍ التحقق من الاختيارات ...')
                                : tr('Stimme abgeben', 'Cast vote', 'الإدلاء بالصوت'),
                      ),

                      style:
                          ElevatedButton
                              .styleFrom(
                        backgroundColor:
                            Color(
                          0xFF0D47A1,
                        ),
                        foregroundColor:
                            Colors.white,
                        padding:
                            EdgeInsets
                                .symmetric(
                          vertical: 16,
                        ),
                      ),
                    ),
                  ),

                  SizedBox(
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
                      icon: Icon(
                        Icons.arrow_back,
                      ),
                      label: Text(
                        tr('Auswahl ändern', 'Change selection', 'تغيير الاختيارات'),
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
            EdgeInsets.all(20),

        child: ConstrainedBox(
          constraints:
              BoxConstraints(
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
                  EdgeInsets.all(
                32,
              ),

              child: Column(
                children: [

                  CircleAvatar(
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

                  SizedBox(
                    height: 24,
                  ),

                  Text(
                    tr('Stimme abgegeben', 'Vote submitted', 'تم الإدلاء بالصوت'),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  SizedBox(
                    height: 14,
                  ),

                  Text(
                    voteSubmissionMessage ??
                        tr('Ihre Stimme wurde erfolgreich gespeichert.', 'Your vote has been saved successfully.', 'تم حفظ صوتك بنجاح.'),

                    textAlign:
                        TextAlign.center,

                    style:
                        TextStyle(
                      fontSize: 17,
                    ),
                  ),

                  SizedBox(
                    height: 18,
                  ),

                  Text(
                    tr('Eine weitere Stimmabgabe für diese Wahl ist mit diesem Konto nicht möglich.', 'This account cannot cast another vote in this election.', 'لا يمكن لهذا الحساب الإدلاء بصوت آخر في هذه الانتخابات.'),

                    textAlign:
                        TextAlign.center,

                    style:
                        TextStyle(
                      color:
                          Color(0xFFABBAD0),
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
          Color(
        0x00000000,
      ),
      appBar: AppBar(
        backgroundColor:
            Color(
          0xFF0D47A1,
        ),
        foregroundColor:
            Colors.white,
        title:
            Text(
          tr('Bundestagswahl', 'German federal election', 'انتخابات البوندستاغ'),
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