import '../design.dart';
import '../lesion_image.dart';
import 'browser_images_stub.dart' if (dart.library.js_interop) 'browser_images.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../db/local_db.dart';
import '../ml/risk_scorer.dart';

class WebImageUploadPage extends StatefulWidget {
  const WebImageUploadPage({super.key});

  @override
  State<WebImageUploadPage> createState() => _WebImageUploadPageState();
}

class _WebImageUploadPageState extends State<WebImageUploadPage> {

  Uint8List? _selectedImageBytes;
  String? _selectedImageName;
  bool _isAnalyzing = false;
  String _step = '';

  final ImagePicker _picker = ImagePicker();

  final _dropTarget = GlobalKey();
  late final VoidCallback _stopDrops;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _stopDrops = listenForDrops(_dropTarget, (file) => _pickImage(drop: file));
  }

  @override
  void dispose() {
    _stopDrops();
    super.dispose();
  }

  Future<void> _pickImage({bool camera = false, XFile? drop}) async {
    if (_isAnalyzing || _picking) return;
    setState(() => _picking = true);
    try {
      final picked = drop ?? await (camera
          ? capturePhoto(context)
          : _picker.pickImage(source: ImageSource.gallery, imageQuality: 80));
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
      if (mounted) {
        _showError(camera
            ? 'Camera unavailable. Allow camera access on HTTPS or choose a file.'
            : 'Could not read image. Choose another file.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _analyze(int caseId) async {
    if (_selectedImageBytes == null) return;
    setState(() {
      _isAnalyzing = true;
      _step = 'Fetching clinical data...';
    });

    try {
      final caseData = await LocalDb.instance.getCase(caseId);
      if (caseData == null) {
        _showError('Case record not found.');
        return;
      }

      setState(() => _step = 'Preparing clinical data...');
      final Map<String, dynamic> clinical = Map<String, dynamic>.from(
          (caseData['clinical_json'] != null && caseData['clinical_json'].toString().isNotEmpty)
              ? jsonDecode(caseData['clinical_json'] as String)
              : {});

      final Map<String, dynamic> demo = Map<String, dynamic>.from(clinical['demographics'] ?? {});
      final Map<String, dynamic> lesion = Map<String, dynamic>.from(clinical['lesionHistory'] ?? {});
      final Map<String, dynamic> exam = Map<String, dynamic>.from(clinical['clinicalExam'] ?? {});
      final Map<String, dynamic> findings = Map<String, dynamic>.from(clinical['associatedFindings'] ?? {});

      final patientId = (caseData['patient_id'] ?? '').toString();
      final patientData = await LocalDb.instance.getPatient(patientId);
      final age = patientData?['age'];
      final sex = patientData?['sex'];
      if (age is! int || age <= 0 || sex is! String || sex.trim().isEmpty) {
        throw Exception('Check patient age and sex, then retry.');
      }

      setState(() => _step = 'Analyzing the image and clinical findings…');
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

      setState(() => _step = 'Saving diagnostics...');
      // Compatibility with servers that require a separate save request.
      if (!result.saved) {
        final imagePathToSave = result.serverImagePath ?? '';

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
        Navigator.pushReplacementNamed(context, '/ai_result', arguments: caseId);
      }
    } catch (e) {
      _showError('Analysis failed. Check the image and connection, then retry.');
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Sentry.high));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final int caseId = ModalRoute.of(context)!.settings.arguments as int;

    return Scaffold(
      backgroundColor: palette.paper,
      appBar: AppBar(
        title: Text('Lesion Image Upload', style: TextStyle(color: palette.ink, fontWeight: FontWeight.bold)),
        backgroundColor: palette.paper,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.ink),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 14 : 32),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 900),
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 16 : 32),
            decoration: palette.panel,
            child: ClinicalColumns(minWidth: 740,
              children: [
                // Left side: Image selector
                Expanded(
                  flex: 1,
                  child: InkWell(
                    key: _dropTarget,
                    onTap: _isAnalyzing || _picking ? null : () => _pickImage(),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      height: MediaQuery.sizeOf(context).width<650?220:380,
                      decoration: BoxDecoration(
                        color: palette.field,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.line),
                      ),
                      child: _picking ? const Center(child: EqualizerBars(semanticsLabel: 'Selecting photo')) : _selectedImageBytes != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: ColoredBox(color: palette.photoMat, child: Image.memory(_selectedImageBytes!, fit: BoxFit.contain)),
                            )
                          : const PhotoPlaceholder(
                              title: 'Drop an image here or choose a file',
                              detail: 'JPEG, PNG or WebP up to 12 MB',
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                // Right side: Controls
                Expanded(
                  flex: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLead('Lesion photo', icon: Icons.photo_camera_outlined, detail: 'Step 2 of 2'),
                      const SizedBox(height: 12),
                      Text(
                        'Check that the entire lesion is visible, in focus and evenly lit.',
                        style: TextStyle(color: palette.secondary, fontSize: 14, height: 1.5),
                      ),
                      const SizedBox(height: 32),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: palette.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: palette.line)),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: palette.gold, size: 20),
                            const SizedBox(width: 14),
                            Flexible(child: Text('Case #$caseId', style: TextStyle(color: palette.ink, fontWeight: FontWeight.bold, fontSize: 13.5))),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 48,
                        child: TextButton.icon(
                          onPressed: _isAnalyzing || _picking ? null : () => _pickImage(camera: true),
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: const Text('Camera'),
                        ),
                      ),
                      if (_isAnalyzing) ...[
                        Column(
                          children: [
                            EqualizerBars(color: palette.brand, semanticsLabel: 'Analyzing image'),
                            const SizedBox(height: 20),
                            Semantics(liveRegion: true, child: Text(_step, textAlign: TextAlign.center, style: TextStyle(color: palette.brand, fontWeight: FontWeight.w600, fontSize: 14))),
                          ],
                        ),
                      ] else ...[
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton(
                            onPressed: _picking || _selectedImageBytes == null ? null : () => _analyze(caseId),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: palette.action,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Analyze image', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
