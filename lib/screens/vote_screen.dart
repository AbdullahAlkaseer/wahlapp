import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'second_vote_screen.dart';
import 'voting_info_screen.dart';
import 'identity_verification_screen.dart';
import '../services/voting_countdown.dart';

class VoteScreen extends StatefulWidget {
  const VoteScreen({
    super.key,
  });

  @override
  State<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends State<VoteScreen> {
  final _countdown = VotingCountdown();
  bool _reidentifying = false;
  void _clockChanged() { if (mounted) setState(() {}); }
  Future<void> _reidentify() async {
    if (_reidentifying || voteSubmissionLoading) return;
    setState(() { _reidentifying = true; });
    final passed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const IdentityVerificationScreen()));
    if (!mounted) return;
    setState(() { _reidentifying = false; });
    if (passed == true) {
      _countdown.clear();
      setState(() { currentStep = 1; voteValidated = false; selectedCandidateId = null; selectedSecondVotePartyId = null; candidates = []; wahlkreisNummer = null; bundesland = null; wahlkreisName = null; });
      await _loadVerifiedAddressAndCandidates();
    }
  }
  static const String electionId = 'btw_2025';

  String tr(String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  int currentStep = 1;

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
  bool savedAddressLoading = false;
  String? savedAddressMessage;

  // Prüfung der fertigen Auswahl
  bool voteValidationLoading = false;
  bool voteValidated = false;
  String? voteValidationMessage;

  // Tatsächliche Speicherung
  bool voteSubmissionLoading = false;
  bool voteSubmitted = false;
  String? voteSubmissionMessage;

  @override
  void initState() {
    super.initState();
    _countdown.addListener(_clockChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadVerifiedAddressAndCandidates();
    });
  }

  Future<void> _loadVerifiedAddressAndCandidates() async {
    if (savedAddressLoading || candidatesLoading) return;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      if (!mounted) return;
      setState(() {
        savedAddressMessage = tr(
          'Sie müssen angemeldet sein, um Ihre Wahldaten zu laden.',
          'You must be signed in to load your voting data.',
          'يجب تسجيل الدخول لتحميل بيانات التصويت.',
        );
      });
      return;
    }

    setState(() {
      savedAddressLoading = true;
      savedAddressMessage = null;
      currentStep = 1;
    });

    try {
      final token = await user.getIdToken();

      if (token == null || token.isEmpty) {
        throw Exception(
          tr(
            'Firebase Token fehlt.',
            'Firebase token is missing.',
            'رمز مصادقة Firebase مفقود.',
          ),
        );
      }

      final response = await http.get(
        Uri.parse(
          'http://127.0.0.1:5000/identity-document/electoral-area',
        ),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (!mounted) return;

      if (response.statusCode != 200 || data['success'] != true) {
        if (data['code'] == 'VERIFICATION_REQUIRED') _countdown.expire();
        throw Exception(
          data['message'] ??
              tr(
                'Ihre bestätigte Wahlkreiszuordnung konnte nicht geladen werden.',
                'Your verified electoral area could not be loaded.',
                'تعذر تحميل الدائرة الانتخابية المؤكدة الخاصة بك.',
              ),
        );
      }

      final seconds = data['remainingSeconds'];
      if (seconds is! int || seconds <= 0) { _countdown.expire(); return; }
      _countdown.start(seconds);
      final area = data['electoralArea'] is Map
          ? Map<String, dynamic>.from(data['electoralArea'] as Map)
          : <String, dynamic>{};

      final nummerRaw = area['wahlkreisNummer'];
      final nummer = nummerRaw is int
          ? nummerRaw
          : int.tryParse(nummerRaw?.toString() ?? '');
      final name = area['wahlkreisName']?.toString().trim() ?? '';
      final state = area['bundesland']?.toString().trim() ?? '';

      if (nummer == null || name.isEmpty || state.isEmpty) {
        throw Exception(
          tr(
            'Die gespeicherte Wahlkreiszuordnung ist unvollständig. Bitte führen Sie die Identitätsprüfung erneut durch.',
            'The stored electoral area is incomplete. Please repeat identity verification.',
            'بيانات الدائرة الانتخابية المحفوظة غير مكتملة. يرجى إعادة التحقق من الهوية.',
          ),
        );
      }

      setState(() {
        wahlkreisNummer = nummer;
        wahlkreisName = name;
        bundesland = state;
      });

      await ladeKandidaten();

      if (!mounted) return;

      if (currentStep != 2) {
        setState(() {
          savedAddressMessage = tr(
            'Die Direktkandidaten konnten nicht automatisch geladen werden.',
            'The direct candidates could not be loaded automatically.',
            'تعذر تحميل المرشحين المباشرين تلقائياً.',
          );
        });
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        savedAddressMessage =
            error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          savedAddressLoading = false;
        });
      }
    }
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
    if (_countdown.value <= 0) return;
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
            countdown: _countdown,
          );
        },
      ),
    );

    if (!mounted || result == null || _countdown.value <= 0) {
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
    if (_countdown.value <= 0) return;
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
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null || token.isEmpty) throw StateError('No authentication');
      final response = await http.post(
        Uri.parse(
          'http://127.0.0.1:5000'
          '/elections/$electionId/validate-vote',
        ),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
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

      if (data['code'] == 'VERIFICATION_REQUIRED') _countdown.expire();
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
    if (voteSubmissionLoading || _countdown.value <= 0) return;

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

      if (data['code'] == 'VERIFICATION_REQUIRED') _countdown.expire();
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
        _countdown.clear();

      } else {

        setState(() {
          voteSubmissionMessage = data['code'] == 'DOCUMENT_ALREADY_USED'
              ? tr('Dieser Ausweis wurde bereits verwendet. Mit einem Ausweis kann nur einmal gewählt werden.', 'This ID card has already been used. Each ID card can only vote once.', 'تم استخدام بطاقة الهوية هذه بالفعل. يمكن التصويت ببطاقة الهوية مرة واحدة فقط.')
              : data['message']?.toString() ??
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
    _countdown.removeListener(_clockChanged);
    _countdown.dispose();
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
                    onPressed: _loadVerifiedAddressAndCandidates,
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
  // WAHLKREISZUORDNUNG
  // =========================================================

  Widget showElectoralAreaLoading() {
    final loading = savedAddressLoading || isLoading || candidatesLoading;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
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
                    radius: 35,
                    backgroundColor: Color(0xFF0D47A1),
                    child: Icon(
                      Icons.location_on,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    tr(
                      'Ihr Wahlkreis wird vorbereitet',
                      'Preparing your constituency',
                      'جارٍ تجهيز دائرتك الانتخابية',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'Ihre bei der Identitätsprüfung bestätigte Wahlkreiszuordnung wird automatisch geladen. Eine Adresse muss beim Wählen nicht erneut verarbeitet werden.',
                      'Your verified electoral area is loaded automatically. Your address does not need to be processed again when voting.',
                      'يتم تحميل دائرتك الانتخابية المؤكدة تلقائياً. لا يلزم معالجة عنوانك مرة أخرى عند التصويت.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: Color(0xFFABBAD0),
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (loading) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      candidatesLoading
                          ? tr(
                              'Direktkandidaten werden geladen...',
                              'Loading direct candidates...',
                              'جارٍ تحميل المرشحين المباشرين...',
                            )
                          : tr(
                              'Bestätigte Wahlkreiszuordnung wird geladen...',
                              'Loading verified electoral area...',
                              'جارٍ تحميل الدائرة الانتخابية المؤكدة...',
                            ),
                      textAlign: TextAlign.center,
                    ),
                  ] else if (savedAddressMessage != null) ...[
                    const Icon(
                      Icons.error_outline,
                      color: Colors.orange,
                      size: 46,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      savedAddressMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.orange),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _loadVerifiedAddressAndCandidates,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          tr(
                            'Erneut laden',
                            'Try again',
                            'إعادة المحاولة',
                          ),
                        ),
                      ),
                    ),
                  ],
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
      bottomNavigationBar: !voteSubmitted && _countdown.value > 0 ? SafeArea(child: Container(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        padding: const EdgeInsets.all(12), child: Text('${tr('Verbleibende Wahlzeit', 'Time left to vote', 'الوقت المتبقي للتصويت')}: ${VotingCountdown.format(_countdown.value)}', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _countdown.value <= 60 ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurface)),
      )) : null,
      body: !voteSubmitted && _countdown.value == 0 && !voteSubmissionLoading ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.timer_off_outlined, size: 56, color: Theme.of(context).colorScheme.error), const SizedBox(height: 16),
        Text(tr('Ihre Wahlfreigabe ist abgelaufen.', 'Your voting authorization has expired.', 'انتهت صلاحية التصويت.'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8), Text(tr('Bitte identifizieren Sie sich erneut. Eine nicht abgegebene Auswahl wird verworfen.', 'Please verify your identity again. Unsubmitted selections are discarded.', 'يرجى التحقق من هويتك مجدداً. تُلغى الاختيارات غير المرسلة.'), textAlign: TextAlign.center),
        const SizedBox(height: 18), FilledButton(onPressed: _reidentifying ? null : _reidentify, child: Text(tr('Erneut identifizieren', 'Verify again', 'التحقق مجدداً'))),
      ]))) :
          currentStep == 0
              ? showExplanation()
              : currentStep == 1
                  ? showElectoralAreaLoading()
                  : currentStep == 2
                      ? showDirectCandidates()
                      : currentStep == 3
                          ? showSummary()
                          : showVoteSuccess(),
    );
  }
}