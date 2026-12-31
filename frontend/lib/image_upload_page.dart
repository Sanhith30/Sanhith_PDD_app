import 'design.dart';
import 'dart:io';
import 'package:file_selector/file_selector.dart' show openFile, XTypeGroup;
import 'lesion_image.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'db/local_db.dart';
import 'ml/risk_scorer.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  IMAGE UPLOAD PAGE  ·  "Surgical Luxury"
//  Preview the selected image and submit it with the case for scoring.
// ─────────────────────────────────────────────────────────────────────────────

class ImageUploadPage extends StatefulWidget {
  const ImageUploadPage({super.key});

  @override
  State<ImageUploadPage> createState() => _ImageUploadPageState();
}

class _ImageUploadPageState extends State<ImageUploadPage>
    with SingleTickerProviderStateMixin {

  Uint8List? _selectedImageBytes;
  String? _selectedImageName;
  bool get _hasImage => _selectedImageBytes != null;
  bool  _isAnalyzing = false;
  String _step = '';

  final ImagePicker _picker = ImagePicker();

  late AnimationController _revealController;
  late Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _revealController = AnimationController(
        duration: const Duration(milliseconds: 160), vsync: this)
      ..forward();
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _revealController, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _revealController.dispose();
    super.dispose();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  IMAGE PICK
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _pickImage(ImageSource? source) async {
    try {
      final picked = source == null
          ? await openFile(acceptedTypeGroups: const [
              XTypeGroup(label: 'Images', mimeTypes: ['image/jpeg', 'image/png', 'image/webp']),
            ])
          : await _picker.pickImage(source: source, imageQuality: 80);
      if (picked == null || !mounted) return;
      final bytes = await readLesionImage(picked);
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = bytes;
        _selectedImageName = picked.name;
      });
    } on FormatException catch (e) {
      if (mounted) _showError(e.message);
    } catch (_) {
      if (mounted) _showError('Could not open image. Check access and try again.');
    }
  }

  Future<void> _analyzeLocal(int caseId) async {
    if (!_hasImage) return;
    setState(() { _isAnalyzing = true; _step = 'Loading clinical data…'; });

    try {
      final caseData = await LocalDb.instance.getCase(caseId);
      if (caseData == null) {
        _showError('Case not found in database.'); return;
      }

      final Map<String, dynamic> clinical =
          Map<String, dynamic>.from(
              (caseData['clinical_json'] != null &&
                      caseData['clinical_json'].toString().isNotEmpty)
                  ? jsonDecode(caseData['clinical_json'] as String)
                  : {});

      final Map<String, dynamic> demo =
          Map<String, dynamic>.from(clinical['demographics'] ?? {});
      final Map<String, dynamic> lesion =
          Map<String, dynamic>.from(clinical['lesionHistory'] ?? {});
      final Map<String, dynamic> exam =
          Map<String, dynamic>.from(clinical['clinicalExam'] ?? {});
      final Map<String, dynamic> findings =
          Map<String, dynamic>.from(clinical['associatedFindings'] ?? {});

      final patientId = (caseData['patient_id'] ?? '').toString();
      final patientData = await LocalDb.instance.getPatient(patientId);
      final age = patientData?['age'];
      final sex = patientData?['sex'];
      if (age is! int || age <= 0 || sex is! String || sex.trim().isEmpty) {
        throw Exception('Check patient age and sex, then retry.');
      }

      // 3. Run Multi-Modal AI analysis (Clinical AI + Image Deep Learning)
      setState(() => _step = 'Analyzing the image and clinical findings…');

      // Flatten the clinical data for the AI model
      final flattenedClinical = {
        "age": age,
        "sex": sex,
        "smoking_status": demo['smokingStatus'] ?? 'No',
        "smoking_duration": int.tryParse(demo['smokingDuration']?.toString() ?? '0') ?? 0,
        "smoking_frequency": demo['smokingFrequency'] ?? '',
        "smokeless_tobacco": (demo['smokelessTobacco'] == true) ? 1 : 0,
        "alcohol": demo['alcohol'] ?? 'No',
        "diabetes": (demo['diabetes'] == true) ? 1 : 0,
        "immunocompromised": (demo['immunocompromised'] == true) ? 1 : 0,
        "autoimmune": (demo['autoimmune'] == true) ? 1 : 0,
        "steroids": (demo['steroids'] == true) ? 1 : 0,
        "chemotherapy": (demo['chemotherapy'] == true) ? 1 : 0,
        "immunosuppressants": (demo['immunosuppressants'] == true) ? 1 : 0,
        "duration": lesion['duration'] ?? '< 2 weeks',
        "onset": lesion['onset'] ?? 'Sudden',
        "recurrence": lesion['recurrence'] ?? 'First episode',
        "pain": lesion['pain'] ?? 'Painful',
        "healing_pattern": lesion['healingPattern'] ?? 'Healing',
        "site": (exam['site'] ?? '').toString().replaceAll('⚠️', '').trim(),
        "size_mm": (exam['size'] as int?) ?? 0,
        "shape": exam['shape'] ?? 'Round/Ovoid',
        "margins": exam['margins'] ?? 'Well-defined',
        "edge": (exam['edge'] ?? '').toString().replaceAll('(Risk ⚠️)', '').trim(),
        "induration": (exam['induration'] == true) ? 1 : 0,
        "bleeding": (exam['bleeding'] == true) ? 1 : 0,
        "lymph_palpable": (findings['lymphPalpable'] == true) ? 1 : 0,
        "tender": (findings['tender']?.toString().toLowerCase() == 'yes') ? 1 : 0,
        "node_mobility": findings['nodeMobility']?.toString() ?? 'Mobile',
        "paraesthesia": (findings['paraesthesia'] == true) ? 1 : 0,
        "weight_loss": (findings['weightLoss'] == true) ? 1 : 0,
        "fever": (findings['fever'] == true) ? 1 : 0,
      };

      final result = await RiskScorer.predictFull(
        caseId: caseId,
        clinicalData: flattenedClinical,
        imageFile: null,
        imageBytes: _selectedImageBytes,
        fileName: _selectedImageName,
      );

      // 4. Save result to backend API
      setState(() => _step = 'Saving results…');
      // Compatibility with servers that require a separate save request.
      if (!result.saved) {
        var imagePathToSave = result.serverImagePath ?? '';
        if (imagePathToSave.isEmpty && !kIsWeb) {
          final dir = await getApplicationDocumentsDirectory();
          imagePathToSave = p.join(dir.path, 'ulcer_$caseId.jpg');
          await File(imagePathToSave).writeAsBytes(_selectedImageBytes!);
        }

        await LocalDb.instance.completeCase(
          caseId:              caseId,
          imagePath:           imagePathToSave,
          riskScore:           result.score,
          clinicalScore:       result.clinicalScore,
          visualScore:         result.visualScore,
          riskCategory:        result.category,
          biopsyRecommendation:result.recommendation,
          confidence:          result.confidence,
          riskExplanation:     result.explanation,
          clinicalSuggestions: result.suggestions,
        );
      }

      if (mounted) {
        Navigator.pushReplacementNamed(context, '/ai_result',
            arguments: caseId);
      }

    } catch (e) {
      _showError('Analysis failed: $e');
    } finally {
      if (mounted) setState(() { _isAnalyzing = false; _step = ''; });
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline, color: Colors.white, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(color: Colors.white))),
      ]),
      backgroundColor: context.palette.action,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 4),
    ));
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final int caseId =
        ModalRoute.of(context)!.settings.arguments as int;

    return Scaffold(
      backgroundColor: context.palette.paper,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(children: [
                  _buildImageCard(),
                  const SizedBox(height: 20),
                  _buildPickerButtons(),
                  const SizedBox(height: 20),
                  _buildGuidanceCard(),
                ]),
              ),
            ),
            _buildAnalyzeButton(caseId),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) => const WorkflowHeader(
    title: 'Capture Lesion',
    detail: 'Check the photo before analysis.',
    step: 2,
  );

  Widget _buildImageCard() {
    final palette = context.palette;
    return Container(
      height: 294, width: double.infinity,
      decoration: BoxDecoration(
        color: _hasImage ? palette.photoMat : palette.field, borderRadius: Sentry.panelRadius,
        border: Border.all(
            color: _hasImage
                ? palette.brand.withAlpha((255 * 0.3).round()) : palette.line,
            width: _hasImage ? 1.5 : 1.0),
        boxShadow: [BoxShadow(color: palette.brand.withAlpha((255 * 0.07).round()),
            blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: _hasImage
          ? ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: Image.memory(_selectedImageBytes!, fit: BoxFit.contain)),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 9),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.check_circle_outline_rounded, color: Sentry.champagne, size: 17),
                    SizedBox(width: 7),
                    Text('Image ready', style: TextStyle(
                        color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            )
          : const PhotoPlaceholder(
              title: 'No image selected',
              detail: 'Take a photo or select one from your device.',
            ),
    );
  }

  Widget _buildPickerButtons() {
    return Row(children: [
      Expanded(child: _buildPickerBtn(
        Icons.camera_alt_rounded,
        !_hasImage ? 'Camera' : 'Retake',
        _isAnalyzing ? null : () => _pickImage(ImageSource.camera),
      )),
      const SizedBox(width: 14),
      Expanded(child: _buildPickerBtn(
        Icons.photo_library_rounded, 'Gallery',
        _isAnalyzing ? null : () => _pickImage(ImageSource.gallery),
      )),
      if (defaultTargetPlatform == TargetPlatform.android)
        IconButton(
          tooltip: 'Choose from Files',
          icon: Icon(Icons.folder_open_rounded, color: context.palette.brand),
          onPressed: _isAnalyzing ? null : () => _pickImage(null),
        ),
    ]);
  }

  Widget _buildPickerBtn(IconData icon, String label, VoidCallback? onTap) {
    final palette = context.palette;
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: palette.surface, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.line, width: 1.2),
            boxShadow: [BoxShadow(color: Colors.black.withAlpha((255 * 0.04).round()),
                blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: palette.brand, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: TextStyle(color: palette.brand, fontSize: 14,
                fontWeight: FontWeight.w600))),
          ]),
        ),
      ),
    );
  }

  Widget _buildGuidanceCard() {
    final palette = context.palette;
    final tips = [
      ('Good lighting',        Icons.wb_sunny_outlined),
      ('Clear focus on ulcer', Icons.center_focus_strong_outlined),
      ('Avoid shadows',        Icons.block_outlined),
      ('Capture full lesion',  Icons.open_in_full_rounded),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: palette.panel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: palette.gold.withAlpha((255 * 0.12).round()),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.tips_and_updates_outlined,
                color: palette.wine, size: 18),
          ),
          const SizedBox(width: 10),
          Flexible(child: Text('Photography tips', style: palette.section)),
        ]),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: tips.map((tip) => Semantics(
            label: tip.$1,
            child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: palette.field,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(tip.$2, size: 13, color: palette.secondary),
              const SizedBox(width: 5),
              Flexible(child: Text(tip.$1, style: TextStyle(color: palette.secondary, fontSize: 12,
                  fontWeight: FontWeight.w500))),
            ]),
          ))).toList(),
        ),
      ]),
    );
  }

  Widget _buildAnalyzeButton(int caseId) {
    final palette = context.palette;
    final bool canAnalyze = _hasImage && !_isAnalyzing;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
      decoration: palette.dock,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_isAnalyzing) ...[
          Semantics(liveRegion: true, child: Text(_step, textAlign: TextAlign.center,
            style: TextStyle(color: palette.secondary, fontSize: 14, fontWeight: FontWeight.w500))),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity, height: 52,
          child: Semantics(
            label: _isAnalyzing ? _step : !_hasImage ? 'Select an image first' : 'Analyze image',
            button: true,
            enabled: canAnalyze,
            child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: canAnalyze ? () => _analyzeLocal(caseId) : null,
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: canAnalyze
                      ? LinearGradient(
                          colors: [palette.action, palette.actionDeep],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight)
                      : null,
                  color: canAnalyze ? null : palette.line,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: canAnalyze
                      ? [BoxShadow(color: palette.brand.withAlpha((255 * 0.18).round()),
                          blurRadius: 16, offset: const Offset(0, 6))]
                      : [],
                ),
                child: Center(
                  child: _isAnalyzing
                      ? EqualizerBars(color: palette.wine, semanticsLabel: 'Analyzing image')
                      : Row(mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                          Icon(
                            !_hasImage
                                ? Icons.camera_alt_outlined
                                : Icons.psychology_rounded,
                            color: !_hasImage
                                ? palette.secondary : Colors.white,
                            size: 20),
                          const SizedBox(width: 10),
                          Flexible(child: Text(
                            !_hasImage
                                ? 'Select an image'
                                : 'Analyze image',
                            style: TextStyle(
                              color: !_hasImage
                                  ? palette.secondary : Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          )),
                          if (_hasImage) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded,
                                color: Colors.white, size: 17),
                          ],
                        ]),
                ),
              ),
            ),
          ),
          ),
        ),
      ]),
    );
  }
}
