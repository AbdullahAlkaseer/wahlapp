import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../services/auth_token_service.dart';
import 'liveness_screen.dart';

class IdentityVerificationScreen extends StatefulWidget {
  const IdentityVerificationScreen({super.key});
  @override
  State<IdentityVerificationScreen> createState() => _IdentityVerificationScreenState();
}

class _IdentityVerificationScreenState extends State<IdentityVerificationScreen> {
  final _picker = ImagePicker();
  Uint8List? _front, _back, _selfie;
  Map<String, dynamic>? _area;
  int _step = 0;
  bool _busy = false;
  String? _error;
  String tr(String de, String en, String ar) {
    final lang = Localizations.localeOf(context).languageCode;
    return lang == 'ar' ? ar : lang == 'en' ? en : de;
  }

  Future<void> _pick(int side, ImageSource source) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final image = await _picker.pickImage(source: source, imageQuality: side == 2 ? 95 : 100,
        preferredCameraDevice: side == 2 ? CameraDevice.front : CameraDevice.rear);
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        if (side == 0) { _front = bytes; _area = null; _selfie = null; }
        if (side == 1) { _back = bytes; _area = null; _selfie = null; }
        if (side == 2) _selfie = bytes;
      });
    } on PlatformException {
      if (mounted) setState(() { _error = tr('Die Kamera oder Bildauswahl konnte nicht geöffnet werden. Prüfen Sie die App-Berechtigungen.', 'Could not open the camera or image picker. Check app permissions.', 'تعذر فتح الكاميرا أو اختيار الصورة. تحقق من أذونات التطبيق.'); });
    } catch (_) {
      if (mounted) setState(() { _error = tr('Das Bild konnte nicht geöffnet werden.', 'Could not open the image.', 'تعذر فتح الصورة.'); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  Future<Map<String, dynamic>> _send(String endpoint, Map<String, Uint8List> images) async {
    final token = await AuthTokenService.getIdToken();
    if (token == null || token.isEmpty) throw Exception(tr('Bitte melden Sie sich erneut an.', 'Please sign in again.', 'يرجى تسجيل الدخول مجدداً.'));
    final request = http.MultipartRequest('POST', Uri.parse('http://127.0.0.1:5000/$endpoint'));
    request.headers['Authorization'] = 'Bearer $token';
    images.forEach((name, bytes) { request.files.add(http.MultipartFile.fromBytes(name, bytes, filename: '$name.jpg')); });
    final response = await http.Response.fromStream(await request.send().timeout(const Duration(seconds: 180))).timeout(const Duration(seconds: 180));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200 || data['success'] != true) throw Exception(data['message'] ?? tr('Die Prüfung konnte nicht abgeschlossen werden.', 'The check could not be completed.', 'تعذر إكمال الفحص.'));
    return data;
  }

  Future<void> _verifyDocument() async {
    if (_busy || _front == null || _back == null) return;
    setState(() { _busy = true; _error = null; _area = null; });
    try {
      final result = await _send('identity-document/verify', {'frontImage': _front!, 'backImage': _back!});
      if (!mounted) return;
      if (result['verificationPassed'] != true || result['electoralArea'] is! Map) throw Exception(result['message'] ?? tr('Bitte scannen Sie den Ausweis erneut.', 'Please scan the ID again.', 'يرجى مسح الهوية مجدداً.'));
      setState(() { _area = Map<String, dynamic>.from(result['electoralArea'] as Map); _back = null; _step = 1; });
    } catch (e) {
      if (mounted) setState(() { _error = e is Exception && e.toString().startsWith('Exception: ') ? e.toString().substring(11) : tr('Die Prüfung konnte nicht abgeschlossen werden. Bitte versuchen Sie es erneut.', 'Could not complete the check. Please try again.', 'تعذر إكمال الفحص. حاول مجدداً.'); });
    } finally { if (mounted) setState(() { _busy = false; }); }
  }

  Future<void> _verifyFace() async {
    if (_busy || _front == null || _selfie == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await _send('face-verify', {'documentImage': _front!, 'selfieImage': _selfie!});
      if (!mounted) return;
      if (result['faceMatch'] != true) throw Exception(result['message'] ?? tr('Gesichtsvergleich nicht erfolgreich. Bitte versuchen Sie es erneut.', 'Face comparison unsuccessful. Please try again.', 'لم تنجح مقارنة الوجه. حاول مجدداً.'));
      setState(() { _selfie = null; _step = 2; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString().startsWith('Exception: ') ? e.toString().substring(11) : tr('Der Gesichtsvergleich ist fehlgeschlagen. Bitte versuchen Sie es erneut.', 'Face comparison failed. Try again.', 'فشلت مقارنة الوجه. حاول مجدداً.'); });
    } finally { if (mounted) setState(() { _busy = false; }); }
  }

  Future<void> _startLiveness() async {
    if (_busy) return;
    final passed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const LivenessScreen()));
    if (!mounted) return;
    if (passed == true) Navigator.pop(context, true);
  }

  void _restart() { setState(() { _front = null; _back = null; _selfie = null; _area = null; _step = 0; _error = null; }); }

  Widget _photo(int side, String title, Uint8List? bytes) {
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 10),
      if (bytes != null) ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(bytes, height: 145, fit: BoxFit.contain))
      else const SizedBox(height: 60, child: Icon(Icons.add_a_photo_outlined, size: 36)),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _busy ? null : () => _pick(side, ImageSource.camera), icon: const Icon(Icons.camera_alt_outlined), label: Text(bytes == null ? tr('Foto aufnehmen', 'Take photo', 'التقاط صورة') : tr('Erneut aufnehmen', 'Retake photo', 'إعادة التصوير'))),
      if (side != 2) TextButton(onPressed: _busy ? null : () => _pick(side, ImageSource.gallery), child: Text(tr('Bild auswählen', 'Choose image', 'اختيار صورة'))),
    ])));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final titles = [tr('Personalausweis', 'Identity card', 'بطاقة الهوية'), tr('Gesichtsvergleich', 'Face comparison', 'مقارنة الوجه'), tr('Lebendigkeit', 'Liveness', 'التحقق من الحيوية')];
    return Scaffold(backgroundColor: colors.surface, appBar: AppBar(title: Text(tr('Identitätsprüfung', 'Identity verification', 'التحقق من الهوية'))),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 650), child: ListView(padding: const EdgeInsets.all(18), children: [
        Text(tr('Schritt ${_step + 1} von 3', 'Step ${_step + 1} of 3', 'الخطوة ${_step + 1} من 3'), style: TextStyle(color: colors.onSurfaceVariant)),
        const SizedBox(height: 8), LinearProgressIndicator(value: (_step + 1) / 3), const SizedBox(height: 20),
        Text(titles[_step], style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 8),
        if (_step == 0) ...[
          Text(tr('Fotografieren Sie beide Seiten Ihres deutschen Personalausweises vollständig und scharf. Ihr Wahlkreis wird automatisch ermittelt. Dafür wird die erkannte Anschrift an den Kartendienst Nominatim übermittelt.', 'Capture both sides of your German identity card clearly and completely. Your constituency is determined automatically using the address and the Nominatim map service.', 'صوّر وجهي بطاقة الهوية الألمانية بوضوح وبشكل كامل. يتم تحديد دائرتك تلقائياً بإرسال العنوان إلى خدمة الخرائط Nominatim.')),
          const SizedBox(height: 12), _photo(0, tr('Vorderseite', 'Front', 'الوجه الأمامي'), _front), _photo(1, tr('Rückseite', 'Back', 'الوجه الخلفي'), _back),
          FilledButton(onPressed: _busy || _front == null || _back == null ? null : _verifyDocument, child: Text(tr('Ausweis prüfen', 'Verify ID', 'التحقق من الهوية'))),
        ] else ...[
          Card(child: ListTile(leading: Icon(Icons.location_on_outlined, color: colors.primary), title: Text('${_area?['wahlkreisNummer']} – ${_area?['wahlkreisName']}'), subtitle: Text('${_area?['bundesland']}'))),
          TextButton(onPressed: _busy ? null : _restart, child: Text(tr('Wahlkreis stimmt nicht? Ausweis erneut scannen', 'Wrong constituency? Scan ID again', 'الدائرة غير صحيحة؟ أعد مسح الهوية'))),
          if (_step == 1) ...[
            Text(tr('Nehmen Sie ein Selfie auf. Schauen Sie direkt in die Kamera.', 'Take a selfie. Look directly at the camera.', 'التقط صورة شخصية وانظر مباشرة إلى الكاميرا.')),
            _photo(2, tr('Selfie', 'Selfie', 'صورة شخصية'), _selfie),
            FilledButton(onPressed: _busy || _selfie == null ? null : _verifyFace, child: Text(tr('Gesicht prüfen', 'Compare face', 'مقارنة الوجه'))),
          ] else ...[
            Icon(Icons.check_circle_outline, size: 60, color: colors.primary), const SizedBox(height: 10),
            Text(tr('Ausweis und Gesicht wurden geprüft. Folgen Sie jetzt den Bewegungsanweisungen.', 'ID and face checked. Follow the movement instructions now.', 'تم فحص الهوية والوجه. اتبع تعليمات الحركة الآن.')),
            const SizedBox(height: 14), FilledButton(onPressed: _startLiveness, child: Text(tr('Lebendigkeit prüfen', 'Start liveness check', 'بدء فحص الحيوية'))),
          ],
        ],
        if (_busy) ...[const SizedBox(height: 16), const LinearProgressIndicator(), const SizedBox(height: 8), Text(tr('Bitte warten, die Prüfung läuft …', 'Checking, please wait …', 'يرجى الانتظار، يجري الفحص …'))],
        if (_error != null) ...[const SizedBox(height: 14), Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: colors.errorContainer, borderRadius: BorderRadius.circular(12)), child: Text(_error!, style: TextStyle(color: colors.onErrorContainer)))],
      ])))));
  }
}
