import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/auth_token_service.dart';
import '../services/voting_countdown.dart';

class _ServerError implements Exception {
  _ServerError(this.message, this.code);
  final String message;
  final String? code;
  @override
  String toString() => message;
}

class LivenessScreen extends StatefulWidget {
  const LivenessScreen({super.key});

  @override
  State<LivenessScreen> createState() => _LivenessScreenState();
}

class _LivenessScreenState extends State<LivenessScreen>
    with WidgetsBindingObserver {
  static const _baseUrl = 'http://127.0.0.1:5000';
  final _client = http.Client();
  final _countdown = VotingCountdown();
  int _step = 0;
  int _total = 9;
  String _pose = "center";
  String? _challengeId;
  String? _nonce;
  CameraController? _camera;
  Timer? _timer;
  int _generation = 0;
  bool _initializing = true;
  bool _running = false;
  bool _busy = false;
  bool _checking = false;
  bool? _passed;
  bool _cameraFailed = false;
  String? _error;
  bool _documentUsed = false;
  String _feedback = 'ready';

  String tr(String de, String en, String ar) {
    final lang = Localizations.localeOf(context).languageCode;
    return lang == 'ar' ? ar : lang == 'en' ? en : de;
  }

  bool get _ready => _camera?.value.isInitialized == true;
  bool _active(int generation) => mounted && generation == _generation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  Future<void> _initCamera() async {
    final generation = ++_generation;
    CameraController? controller;
    if (mounted) {
      setState(() { _initializing = true; _cameraFailed = false; _error = null; });
    }
    try {
      final cameras = await availableCameras();
      if (!_active(generation)) return;
      final front = cameras.where((c) => c.lensDirection == CameraLensDirection.front);
      if (front.isEmpty) throw StateError('No front camera');
      controller = CameraController(front.first, ResolutionPreset.medium, enableAudio: false);
      await controller.initialize();
      if (!_active(generation)) { await controller.dispose(); return; }
      setState(() { _camera = controller; _initializing = false; });
    } catch (e) {
      if (controller != null) await controller.dispose();
      if (!_active(generation)) return;
      setState(() { _initializing = false; _cameraFailed = true; _error = tr('Kamera konnte nicht gestartet werden. Bitte prüfen Sie die Kameraberechtigung.', 'Could not start camera. Check camera permission.', 'تعذر تشغيل الكاميرا. تحقق من إذن الكاميرا.'); });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      ++_generation;
      _timer?.cancel();
      final old = _camera;
      _camera = null;
      old?.dispose();
      if (mounted) {
        setState(() {
          _running = false; _busy = false; _checking = false;
          _initializing = false;
          if (_passed != true) { _step = 0; _pose = "center"; _challengeId = null; _nonce = null; _feedback = 'ready'; }
        });
      }
    } else if (state == AppLifecycleState.resumed && _camera == null && _passed != true) {
      _initCamera();
    }
  }

  Future<void> _start() async {
    if (!_ready || _running || _busy || _checking) return;
    final generation = ++_generation;
    setState(() {
      _step = 0; _pose = 'center'; _challengeId = null; _nonce = null;
      _error = null; _passed = null; _running = true; _busy = true; _feedback = 'hold';
    });
    try {
      final result = await _send('liveness-start', {});
      if (!_active(generation)) return;
      setState(() { _applyChallenge(result); _busy = false; });
      _schedule(generation, const Duration(seconds: 2));
    } catch (e) {
      if (_active(generation)) setState(() { _running = false; _busy = false; _error = _message(e); });
    }
  }

  void _applyChallenge(Map<String, dynamic> data) {
    final id = data['challengeId'];
    final nonce = data['nonce'];
    final pose = data['pose'];
    final step = data['step'];
    final total = data['total'];
    if (id is! String || nonce is! String || pose is! String ||
        !['center', 'left', 'right'].contains(pose) || step is! int ||
        total is! int || total <= 0 || step < 0 || step >= total) {
      throw StateError('Ungültige Serverantwort.');
    }
    _challengeId = id; _nonce = nonce; _pose = pose;
    _step = step; _total = total;
    _feedback = data['feedback'] is String ? data['feedback'] as String : 'hold';
  }

  void _stop() {
    ++_generation;
    _timer?.cancel();
    setState(() { _running = false; _busy = false; _step = 0; _pose = 'center';
      _challengeId = null; _nonce = null; _feedback = 'ready'; });
  }

  void _schedule(int generation, Duration delay) {
    _timer?.cancel();
    if (_active(generation) && _running) {
      _timer = Timer(delay, () => _sample(generation));
    }
  }

  Future<Map<String, dynamic>> _send(String endpoint, Map<String, Uint8List> images, {Map<String, String> fields = const {}}) async {
    final token = await AuthTokenService.getIdToken();
    if (token == null || token.isEmpty) {
      throw Exception(tr('Bitte melden Sie sich erneut an.', 'Please sign in again.', 'يرجى تسجيل الدخول مجدداً.'));
    }
    final request = http.MultipartRequest('POST', Uri.parse('$_baseUrl/$endpoint'));
    request.headers['Authorization'] = 'Bearer $token';
    request.fields.addAll(fields);
    for (final entry in images.entries) {
      request.files.add(http.MultipartFile.fromBytes(entry.key, entry.value, filename: '${entry.key}.jpg'));
    }
    final response = await _client.send(request).timeout(const Duration(seconds: 15));
    final body = await response.stream.bytesToString().timeout(const Duration(seconds: 15));
    final data = Map<String, dynamic>.from(jsonDecode(body) as Map);
    if (response.statusCode != 200 || data['success'] != true) {
      throw _ServerError('${data['message'] ?? tr('Anfrage fehlgeschlagen (${response.statusCode}).', 'Request failed (${response.statusCode}).', 'فشل الطلب (${response.statusCode}).')}', data['code'] as String?);
    }
    return data;
  }

  Future<void> _sample(int generation) async {
    if (!_active(generation) || !_running || _busy || !_ready) return;
    final id = _challengeId;
    final nonce = _nonce;
    if (id == null || nonce == null) return;
    setState(() { _busy = true; });
    bool nextStep = false;
    XFile? shot;
    try {
      shot = await _camera!.takePicture();
      final bytes = await shot.readAsBytes();
      if (!_active(generation)) return;
      final result = await _send('liveness-frame', {'image': bytes}, fields: {'challengeId': id, 'nonce': nonce});
      if (!_active(generation)) return;
      if (result['verificationCompleted'] == true && result['livenessPassed'] == true) {
        final seconds = result['remainingSeconds'];
        if (seconds is! int || seconds <= 0) throw StateError('Wahlfreigabe fehlt.');
        _countdown.start(seconds);
        final camera = _camera;
        setState(() { _camera = null; _passed = true; _running = false; _step = _total;
          _challengeId = null; _nonce = null; _feedback = 'success'; });
        await camera?.dispose();
      } else {
        final previousStep = _step;
        setState(() { _applyChallenge(result); });
        nextStep = previousStep != _step;
      }
    } catch (e) {
      if (_active(generation)) setState(() { _running = false; _error = _message(e); });
    } finally {
      if (!kIsWeb && shot != null) {
        try { await File(shot.path).delete(); } catch (_) { /* OS cache cleanup remains available. */ }
      }
      if (_active(generation)) setState(() { _busy = false; });
    }
    if (_active(generation) && _running) {
      _schedule(generation, Duration(milliseconds: nextStep ? 1600 : 850));
    }
  }

  String _message(Object e) {
    if (e is _ServerError && e.code == 'DOCUMENT_ALREADY_USED') {
      _documentUsed = true;
      return tr('Dieser Ausweis wurde bereits verwendet. Mit einem Ausweis kann nur einmal gewählt werden.', 'This ID card has already been used. Each ID card can only vote once.', 'تم استخدام بطاقة الهوية هذه بالفعل. يمكن التصويت ببطاقة الهوية مرة واحدة فقط.');
    }
    if (e is TimeoutException) return tr('Backend antwortet nicht. Prüfen Sie die USB-Verbindung.', 'Backend did not respond. Check the connection.', 'الخادم لا يستجيب. تحقق من الاتصال.');
    if (e is CameraException) return tr('Kameraaufnahme fehlgeschlagen. Bitte prüfen Sie die Kameraberechtigung.', 'Camera capture failed. Check camera permission.', 'فشل التصوير. تحقق من إذن الكاميرا.');
    return e.toString().replaceFirst('Exception: ', '');
  }

  String get _instruction {
    if (_passed == true) return tr('Identität erfolgreich bestätigt', 'Identity verified', 'تم تأكيد الهوية');
    if (_checking) return tr('Die Aufnahmen werden geprüft', 'Checking your photos', 'جارٍ التحقق من الصور');
    if (_passed == false) return tr('Prüfung nicht bestanden', 'Check not passed', 'لم يتم اجتياز الاختبار');
    if (_pose == 'center') return tr('Schauen Sie geradeaus', 'Look straight ahead', 'انظر إلى الأمام');
    if (_pose == 'left') return tr('Drehen Sie den Kopf nach links', 'Turn your head to your left', 'أدر رأسك إلى يسارك');
    return tr('Drehen Sie den Kopf nach rechts', 'Turn your head to your right', 'أدر رأسك إلى يمينك');
  }

  String get _feedbackText {
    switch (_feedback) {
      case 'padUncertain': return tr('Aufnahme nicht eindeutig. Halten Sie das Handy ruhig bei guter Beleuchtung.', 'Capture inconclusive. Hold the phone steady in good light.', 'الصورة غير واضحة بما يكفي. ثبّت الهاتف في إضاءة جيدة.');
      case 'noFace': return tr('Kein Gesicht erkannt. Bleiben Sie mittig im Bild.', 'No face detected. Stay centered.', 'لم يتم اكتشاف الوجه. ابق في منتصف الصورة.');
      case 'turn': return tr('Position noch nicht erkannt. Folgen Sie der Anweisung.', 'Position not yet detected. Follow the instruction.', 'لم يتم اكتشاف الوضعية. اتبع التعليمات.');
      case 'stable': return tr('Position erkannt. Bitte kurz halten.', 'Position detected. Hold still briefly.', 'تم اكتشاف الوضعية. اثبت قليلاً.');
      case 'hold': return tr('Halten Sie die angezeigte Position. Die Aufnahme erfolgt automatisch.', 'Hold the shown position. Photos are taken automatically.', 'حافظ على الوضعية الموضحة. يتم التصوير تلقائياً.');
      case 'checking': return tr('Die abschließende Prüfung läuft auf dem Server.', 'Final server verification is running.', 'يجري التحقق النهائي على الخادم.');
      case 'success': return tr('Alle Prüfungen wurden serverseitig bestätigt.', 'All checks were confirmed by the server.', 'تم تأكيد جميع الفحوص على الخادم.');
      case 'failed': return tr('Die Bewegungen konnten nicht bestätigt werden. Wiederholen Sie die Prüfung.', 'Movements could not be confirmed. Repeat the check.', 'تعذر تأكيد الحركات. أعد الاختبار.');
      default: return tr('Halten Sie das Handy ruhig auf Augenhöhe. Tippen Sie auf Start. Es sind keine weiteren Fototasten nötig.', 'Hold the phone steady at eye level. Tap Start. No further photo buttons are needed.', 'أمسك الهاتف بثبات على مستوى العين. اضغط بدء. لا تحتاج إلى أزرار تصوير أخرى.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final progress = _passed == true ? _total : _step;
    final actionLabel = _documentUsed ? tr('Zurück', 'Back', 'رجوع') : _passed == true ? tr('Jetzt wählen', 'Vote now', 'صوّت الآن') : _checking ? tr('Prüfung läuft …', 'Checking …', 'جارٍ التحقق …') : _running ? tr('Anhalten', 'Stop', 'إيقاف') : _cameraFailed ? tr('Kamera erneut öffnen', 'Retry camera', 'إعادة فتح الكاميرا') : _passed == false || _error != null ? tr('Erneut versuchen', 'Try again', 'حاول مجدداً') : tr('Automatische Prüfung starten', 'Start automatic check', 'بدء الفحص التلقائي');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Liveness-Prüfung', 'Liveness check', 'اختبار الحيوية'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Schritt ${progress == _total ? _total : progress + 1} von $_total', 'Step ${progress == _total ? _total : progress + 1} of $_total', 'الخطوة ${progress == _total ? _total : progress + 1} من $_total'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress / _total, minHeight: 7),
            const SizedBox(height: 12),
            Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(16)), child: Column(children: [
              Text(_instruction, textAlign: TextAlign.center, style: TextStyle(color: colors.onPrimaryContainer, fontSize: 23, fontWeight: FontWeight.bold)),
              const SizedBox(height: 9),
              Text(_feedbackText, textAlign: TextAlign.center, style: TextStyle(color: colors.onPrimaryContainer, fontSize: 16, height: 1.35)),
            ])),
            const SizedBox(height: 14),
            if (_initializing) const Center(child: CircularProgressIndicator())
            else if (_documentUsed) Icon(Icons.block, size: 72, color: colors.error)
            else if (_ready && _passed != true) LayoutBuilder(builder: (context, constraints) {
              final height = (MediaQuery.sizeOf(context).height * 0.35).clamp(180.0, 300.0).toDouble();
              return ClipRRect(borderRadius: BorderRadius.circular(16), child: ColoredBox(color: Colors.black, child: SizedBox(height: height, width: constraints.maxWidth, child: Center(child: CameraPreview(_camera!)))));
            })
            else if (_passed == true) ...[
              Icon(Icons.verified, size: 72, color: colors.primary),
              ValueListenableBuilder<int>(valueListenable: _countdown, builder: (context, seconds, _) => Text(seconds <= 0 ? tr('Wahlfreigabe abgelaufen. Bitte identifizieren Sie sich erneut.', 'Voting authorization expired. Verify again.', 'انتهت صلاحية التصويت. تحقق مجدداً.') : '${tr('Verbleibende Wahlzeit', 'Time left to vote', 'الوقت المتبقي للتصويت')}: ${VotingCountdown.format(seconds)}', textAlign: TextAlign.center, style: TextStyle(color: seconds <= 60 ? colors.error : colors.onSurface, fontSize: 20, fontWeight: FontWeight.bold))),
            ],
            if (_busy || _checking) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: colors.errorContainer, borderRadius: BorderRadius.circular(12)), child: Text(_error!, style: TextStyle(color: colors.onErrorContainer, fontSize: 15))),
            ],
          ]),
        ),
      ),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
        onPressed: _documentUsed ? () => Navigator.pop(context, false) : _checking || _initializing || _busy ? null : _passed == true ? () => Navigator.pop(context, _countdown.value > 0) : _running ? _stop : _cameraFailed || !_ready ? () => _initCamera() : _start,
        icon: Icon(_documentUsed ? Icons.arrow_back : _passed == true ? Icons.check : _running ? Icons.stop_circle_outlined : Icons.play_arrow),
        label: Text(actionLabel, textAlign: TextAlign.center),
      ))),
    );
  }

  @override
  void dispose() {
    ++_generation;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _countdown.dispose();
    _client.close();
    _camera?.dispose();
    super.dispose();
  }
}
