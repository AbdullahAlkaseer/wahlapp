import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../services/auth_token_service.dart';
import 'liveness_screen.dart';

class IdentityVerificationScreen extends StatefulWidget {
  IdentityVerificationScreen({super.key});

  @override
  State<IdentityVerificationScreen> createState() =>
      _IdentityVerificationScreenState();
}

class _IdentityVerificationScreenState
    extends State<IdentityVerificationScreen> {
  final ImagePicker _picker = ImagePicker();

  String tr(String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    return language == 'en' ? en : de;
  }


  Uint8List? _imageBytes;
  Uint8List? _selfieBytes;

  String? _surname;
  String? _forename;
  String? _dateOfBirth;
  String? _nationality;

  // Aus dem Ausweis gelesene Adresse (noch nicht bestätigt).
  String? _strasse;
  String? _hausnummer;
  String? _plz;
  String? _ort;
  bool _addressComplete = false;
  bool _ocrProcessed = false;

  String _rawText = '';

  bool _isLoading = false;
  bool _ocrSuccessful = false;

  bool _isFaceChecking = false;
  bool? _faceMatch;
  double? _similarity;

  // =========================================================
  // FIREBASE TOKEN
  // =========================================================

  Future<String> _getToken() async {
    final token = await AuthTokenService.getIdToken();

    if (token == null || token.isEmpty) {
      throw Exception(
        tr('Benutzer ist nicht angemeldet.', 'User is not signed in.',
                      'المستخدم غير مسجل الدخول.'),
      );
    }

    return token;
  }

  // =========================================================
  // AUSWEISBILD AUSWÄHLEN
  // =========================================================

  Future<void> pickImage() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );

    if (image == null) return;

    final bytes = await image.readAsBytes();

    if (!mounted) return;

    setState(() {
      _imageBytes = bytes;

      _surname = null;
      _forename = null;
      _dateOfBirth = null;
      _nationality = null;
      _strasse = null;
      _hausnummer = null;
      _plz = null;
      _ort = null;
      _addressComplete = false;
      _ocrProcessed = false;

      _rawText = '';
      _ocrSuccessful = false;

      _faceMatch = null;
      _similarity = null;
      _selfieBytes = null;
    });
  }

  // =========================================================
  // SELFIE AUFNEHMEN
  // =========================================================

  Future<void> takeSelfie() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 90,
    );

    if (image == null) return;

    final bytes = await image.readAsBytes();

    if (!mounted) return;

    setState(() {
      _selfieBytes = bytes;
      _faceMatch = null;
      _similarity = null;
    });
  }

  // =========================================================
  // OCR
  // =========================================================

  Future<void> sendImageToOcr() async {
    if (_imageBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Bitte zuerst ein Ausweisbild auswählen.', 'Please select an ID document image first.',
                      'يرجى اختيار صورة لوثيقة الهوية أولاً.'),
          ),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _ocrSuccessful = false;
      _ocrProcessed = false;
      _strasse = null;
      _hausnummer = null;
      _plz = null;
      _ort = null;
      _addressComplete = false;
    });

    try {
      final token = await _getToken();

      final uri = Uri.parse(
        'http://127.0.0.1:5000/ocr',
      );

      final request = http.MultipartRequest(
        'POST',
        uri,
      );

      // Firebase ID Token an Backend senden.
      request.headers['Authorization'] =
          'Bearer $token';

      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          _imageBytes!,
          filename: 'ausweis.jpg',
        ),
      );

      final response = await request.send();

      final responseBody =
          await response.stream.bytesToString();

      final Map<String, dynamic> result =
          jsonDecode(responseBody);

      if (response.statusCode == 200 &&
          result['success'] == true) {
        final Map<String, dynamic> data =
            Map<String, dynamic>.from(
          result['data'] ?? {},
        );

        final Map<String, dynamic> address =
            result['address'] is Map
                ? Map<String, dynamic>.from(result['address'] as Map)
                : <String, dynamic>{};

        if (!mounted) return;

        setState(() {
          _ocrProcessed = true;
          _strasse = address['strasse']?.toString();
          _hausnummer = address['hausnummer']?.toString();
          _plz = address['plz']?.toString();
          _ort = address['ort']?.toString();
          _addressComplete = result['addressComplete'] == true;
          _surname =
              data['surname']?.toString();

          _forename =
              data['forename']?.toString();

          _dateOfBirth =
              data['dateOfBirth']?.toString();

          _nationality =
              data['nationality']?.toString();

          _rawText =
              result['rawText']?.toString() ?? '';

          _ocrSuccessful =
              result['verificationPassed'] == true;
        });

        if (_ocrSuccessful) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr('OCR-Erkennung erfolgreich.', 'OCR recognition successful.',
                      'تم التعرف على بيانات الوثيقة بنجاح.'),
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr('Das Ausweisdokument konnte nicht vollständig erkannt werden.', 'The ID document could not be fully recognized.',
                      'تعذر التعرف على وثيقة الهوية بالكامل.'),
              ),
            ),
          );
        }
      } else {
        throw Exception(
          result['message'] ??
              tr('OCR-Erkennung fehlgeschlagen.', 'OCR recognition failed.',
                      'فشل التعرف على بيانات الوثيقة.'),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Fehler bei der OCR-Erkennung: $e', 'OCR recognition error: $e',
                      'خطأ أثناء التعرف على بيانات الوثيقة: $e'),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // =========================================================
  // GESICHT VERGLEICHEN
  // =========================================================

  Future<void> verifyFace() async {
    if (!_ocrSuccessful) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Bitte zuerst die OCR-Prüfung erfolgreich abschließen.', 'Please complete the OCR check successfully first.',
                      'يرجى إكمال فحص الوثيقة بنجاح أولاً.'),
          ),
        ),
      );
      return;
    }

    if (_imageBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Bitte zuerst ein Ausweisbild auswählen.', 'Please select an ID document image first.',
                      'يرجى اختيار صورة لوثيقة الهوية أولاً.'),
          ),
        ),
      );
      return;
    }

    if (_selfieBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Bitte zuerst ein Selfie aufnehmen.', 'Please take a selfie first.',
                      'يرجى التقاط صورة شخصية أولاً.'),
          ),
        ),
      );
      return;
    }

    setState(() {
      _isFaceChecking = true;
      _faceMatch = null;
      _similarity = null;
    });

    try {
      final token = await _getToken();

      final uri = Uri.parse(
        'http://127.0.0.1:5000/face-verify',
      );

      final request = http.MultipartRequest(
        'POST',
        uri,
      );

      // Firebase ID Token an Backend senden.
      request.headers['Authorization'] =
          'Bearer $token';

      request.files.add(
        http.MultipartFile.fromBytes(
          'documentImage',
          _imageBytes!,
          filename: 'ausweis.jpg',
        ),
      );

      request.files.add(
        http.MultipartFile.fromBytes(
          'selfieImage',
          _selfieBytes!,
          filename: 'selfie.jpg',
        ),
      );

      final response = await request.send();

      final responseBody =
          await response.stream.bytesToString();

      final Map<String, dynamic> result =
          jsonDecode(responseBody);

      if (response.statusCode == 200 &&
          result['success'] == true) {
        if (!mounted) return;

        setState(() {
          _faceMatch =
              result['faceMatch'] == true;

          final value = result['similarity'];

          if (value is num) {
            _similarity = value.toDouble();
          }
        });

        if (_faceMatch == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr('Gesichtsvergleich erfolgreich.', 'Face comparison successful.',
                      'نجحت مطابقة الوجه.'),
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr('Die Gesichter stimmen nicht überein.', 'The faces do not match.',
                      'الوجهان غير متطابقين.'),
              ),
            ),
          );
        }
      } else {
        throw Exception(
          result['message'] ??
              tr('Gesichtsvergleich fehlgeschlagen.', 'Face comparison failed.',
                      'فشلت مطابقة الوجه.'),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Fehler beim Gesichtsvergleich: $e', 'Face comparison error: $e',
                      'خطأ أثناء مطابقة الوجه: $e'),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isFaceChecking = false;
        });
      }
    }
  }

  // =========================================================
  // DATENZEILE
  // =========================================================

  Widget dataRow(
    String title,
    String? value,
  ) {
    final displayValue =
        value == null || value.trim().isEmpty
            ? tr('Nicht erkannt', 'Not recognized',
                      'لم يتم التعرف عليه')
            : value;

    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: 8,
      ),
      child: Row(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Text(displayValue),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // UI
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: Color(0xFF0B1930),
        cardColor: Color(0xFF192A43),
        textTheme: Theme.of(context).textTheme.apply(
          bodyColor: Color(0xFFF5F8FF),
          displayColor: Color(0xFFF5F8FF),
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Color(0xFF79B8FF),
          brightness: Brightness.dark,
          surface: Color(0xFF192A43),
        ),
      ),
      child: Builder(builder: (context) => Scaffold(
      backgroundColor:
          Color(0xFF0B1930),
      appBar: AppBar(
        backgroundColor:
            Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: Text(
          tr('Identitätsprüfung', 'Identity verification',
                      'التحقق من الهوية'),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.badge,
              size: 80,
              color: Color(0xFF0D47A1),
            ),

            SizedBox(height: 20),

            Text(
              tr('Personalausweis prüfen', 'Verify identity document',
                      'فحص وثيقة الهوية'),
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),

            SizedBox(height: 10),

            Text(
              tr('Wähle ein Bild deines Ausweisdokuments aus. Die relevanten Daten werden automatisch erkannt.', 'Select an image of your identity document. The relevant information will be recognized automatically.',
                      'اختر صورة لوثيقة هويتك. سيتم التعرف على البيانات المطلوبة تلقائياً.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
              ),
            ),

            SizedBox(height: 25),

            // ===============================================
            // AUSWEISVORSCHAU
            // ===============================================

            if (_imageBytes != null)
              ClipRRect(
                borderRadius:
                    BorderRadius.circular(16),
                child: Image.memory(
                  _imageBytes!,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.contain,
                ),
              )
            else
              Container(
                height: 220,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Color(0xFF192A43),
                  borderRadius:
                      BorderRadius.circular(16),
                  border: Border.all(
                    color: Color(0xFF34445E),
                  ),
                ),
                child: Center(
                  child: Text(
                    tr('Noch kein Bild ausgewählt', 'No image selected yet',
                      'لم يتم اختيار صورة بعد'),
                  ),
                ),
              ),

            SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed:
                    _isLoading ? null : pickImage,
                icon: Icon(
                  Icons.photo_library,
                ),
                label: Text(
                  tr('Ausweisbild auswählen', 'Select ID document image',
                      'اختيار صورة الهوية'),
                ),
              ),
            ),

            SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed:
                    _isLoading
                        ? null
                        : sendImageToOcr,
                icon: Icon(
                  Icons.document_scanner,
                ),
                label: Text(
                  _isLoading
                      ? tr('OCR läuft...', 'OCR in progress...',
                      'جارٍ فحص الوثيقة...')
                      : tr('Ausweis prüfen', 'Check ID document',
                      'فحص الهوية'),
                ),
              ),
            ),

            if (_isLoading) ...[
              SizedBox(height: 25),
              CircularProgressIndicator(),
            ],

            // ===============================================
            // OCR ERGEBNIS
            // ===============================================

            // ===============================================
            // OCR-ADRESSE (NOCH NICHT BESTÄTIGT)
            // ===============================================
            if (_ocrProcessed) ...[
              SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Color(0xFF192A43),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Color(0xFF34445E)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Adresse aus dem Ausweis (OCR)', 'Address from ID document (OCR)',
                      'العنوان المستخرج من وثيقة الهوية'),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Divider(height: 24),
                    dataRow(tr('Straße:', 'Street:',
                      'الشارع:'), _strasse),
                    dataRow(tr('Hausnummer:', 'House number:',
                      'رقم المبنى:'), _hausnummer),
                    dataRow(tr('PLZ:', 'Postal code:',
                      'الرمز البريدي:'), _plz),
                    dataRow(tr('Ort:', 'City:',
                      'المدينة:'), _ort),
                    SizedBox(height: 10),
                    Text(
                      _addressComplete
                          ? tr('Adresse erkannt. Bitte vor der Wahlkreisermittlung prüfen und bestätigen.', 'Address recognized. Please check and confirm it before determining your constituency.',
                      'تم التعرف على العنوان. يرجى مراجعته وتأكيده قبل تحديد الدائرة الانتخابية.')
                          : tr('Adresse unvollständig erkannt. Bitte später manuell ergänzen oder korrigieren.', 'Address not fully recognized. Please complete or correct it manually later.',
                      'لم يتم التعرف على العنوان بالكامل. يرجى استكماله أو تصحيحه يدوياً لاحقاً.'),
                      style: TextStyle(
                        color: _addressComplete
                            ? Colors.orange.shade800
                            : Colors.red.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_ocrSuccessful) ...[
              SizedBox(height: 30),

              Container(
                width: double.infinity,
                padding:
                    EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Color(0xFF192A43),
                  borderRadius:
                      BorderRadius.circular(18),
                  border: Border.all(
                    color: Color(0xFF34445E),
                  ),
                ),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons
                              .verified_user_outlined,
                          color:
                              Color(0xFF0D47A1),
                        ),
                        SizedBox(width: 10),
                        Text(
                          tr('Erkannte Daten', 'Recognized data',
                      'البيانات المستخرجة'),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight:
                                FontWeight.bold,
                          ),
                        ),
                      ],
                    ),

                    Divider(height: 30),

                    dataRow(
                      tr('Nachname:', 'Last name:',
                      'اسم العائلة:'),
                      _surname,
                    ),

                    dataRow(
                      tr('Vorname:', 'First name:',
                      'الاسم الأول:'),
                      _forename,
                    ),

                    dataRow(
                      tr('Geburtsdatum:', 'Date of birth:',
                      'تاريخ الميلاد:'),
                      _dateOfBirth,
                    ),

                    dataRow(
                      tr('Nationalität:', 'Nationality:',
                      'الجنسية:'),
                      _nationality,
                    ),
                  ],
                ),
              ),

              if (_rawText.isNotEmpty) ...[
                SizedBox(height: 20),

                ExpansionTile(
                  title: Text(
                    tr('OCR-Rohtext anzeigen', 'Show raw OCR text',
                      'عرض النص المستخرج من الوثيقة'),
                  ),
                  children: [
                    Container(
                      width: double.infinity,
                      padding:
                          EdgeInsets.all(
                        16,
                      ),
                      child: SelectableText(
                        _rawText,
                      ),
                    ),
                  ],
                ),
              ],

              // =============================================
              // SELFIE
              // =============================================

              SizedBox(height: 30),

              Divider(),

              SizedBox(height: 20),

              Icon(
                Icons.face,
                size: 60,
                color: Color(0xFF0D47A1),
              ),

              SizedBox(height: 12),

              Text(
                tr('Selfie aufnehmen', 'Take a selfie',
                      'التقاط صورة شخصية'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),

              SizedBox(height: 10),

              Text(
                tr('Nimm ein Selfie auf. Das Gesicht wird mit dem Foto auf dem Ausweisdokument verglichen.', 'Take a selfie. Your face will be compared with the photo on your identity document.',
                      'التقط صورة شخصية. ستتم مقارنة وجهك بالصورة الموجودة في وثيقة الهوية.'),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: 20),

              if (_selfieBytes != null)
                ClipRRect(
                  borderRadius:
                      BorderRadius.circular(16),
                  child: Image.memory(
                    _selfieBytes!,
                    height: 220,
                    width: double.infinity,
                    fit: BoxFit.contain,
                  ),
                )
              else
                Container(
                  height: 180,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Color(0xFF192A43),
                    borderRadius:
                        BorderRadius.circular(
                      16,
                    ),
                    border: Border.all(
                      color:
                          Color(0xFF34445E),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      tr('Noch kein Selfie aufgenommen', 'No selfie taken yet',
                      'لم يتم التقاط صورة شخصية بعد'),
                    ),
                  ),
                ),

              SizedBox(height: 15),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: takeSelfie,
                  icon: Icon(
                    Icons.camera_alt,
                  ),
                  label: Text(
                    tr('Selfie aufnehmen', 'Take a selfie',
                      'التقاط صورة شخصية'),
                  ),
                ),
              ),

              SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed:
                      _isFaceChecking
                          ? null
                          : verifyFace,
                  icon: Icon(
                    Icons
                        .face_retouching_natural,
                  ),
                  label: Text(
                    _isFaceChecking
                        ? tr('Gesichter werden verglichen...', 'Comparing faces...',
                      'جارٍ مقارنة الوجهين...')
                        : tr('Gesichter vergleichen', 'Compare faces',
                      'مقارنة الوجهين'),
                  ),
                ),
              ),

              if (_isFaceChecking) ...[
                SizedBox(height: 20),
                CircularProgressIndicator(),
              ],

              // =============================================
              // FACE ERGEBNIS
              // =============================================

              if (_faceMatch != null) ...[
                SizedBox(height: 25),

                Container(
                  width: double.infinity,
                  padding:
                      EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _faceMatch == true
                        ? Color(
                            0xFFE8F5E9,
                          )
                        : Color(
                            0xFFFFEBEE,
                          ),
                    borderRadius:
                        BorderRadius.circular(
                      16,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        _faceMatch == true
                            ? Icons.verified
                            : Icons
                                .error_outline,
                        size: 45,
                        color:
                            _faceMatch == true
                                ? Colors.green
                                : Colors.red,
                      ),

                      SizedBox(
                        height: 10,
                      ),

                      Text(
                        _faceMatch == true
                            ? tr('Gesicht erfolgreich bestätigt', 'Face successfully verified',
                      'تم التحقق من الوجه بنجاح')
                            : tr('Gesichter stimmen nicht überein', 'Faces do not match',
                      'الوجهان غير متطابقين'),
                        textAlign:
                            TextAlign.center,
                        style:
                            TextStyle(
                          fontSize: 18,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      if (_similarity !=
                          null) ...[
                        SizedBox(
                          height: 8,
                        ),
                        Text(
                          '${tr('Ähnlichkeitswert', 'Similarity score',
                      'درجة التشابه')}: ${_similarity!.toStringAsFixed(3)}',
                        ),
                      ],
                    ],
                  ),
                ),

                // ===========================================
                // LIVENESS
                // ===========================================

                if (_faceMatch == true) ...[
                  SizedBox(
                    height: 20,
                  ),

                  SizedBox(
                    width:
                        double.infinity,
                    height: 52,
                    child:
                        ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (context) =>
                                    LivenessScreen(),
                          ),
                        );
                      },
                      icon: Icon(
                        Icons.security,
                      ),
                      label: Text(
                        tr('Liveness-Prüfung starten', 'Start liveness check',
                      'بدء فحص حيوية الوجه'),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    )),
    );
  }
}