import 'design.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'db/local_db.dart';
import 'db/session.dart';
import 'consent_check.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NEW CASE PAGE  ·  "Surgical Luxury" design system
//  ✅ On patient search: auto-fills ALL previous clinical data
//  ✅ On submit: saves all clinical data back to patients collection
//  ✅ New patient: clean blank form
// ─────────────────────────────────────────────────────────────────────────────

class NewCasePage extends StatefulWidget {
  const NewCasePage({super.key});

  @override
  State<NewCasePage> createState() => _NewCasePageState();
}

class _NewCasePageState extends State<NewCasePage> {

  // ── Controllers ───────────────────────────────────────────────────────────
  final _idController        = TextEditingController();
  final _nameController      = TextEditingController();
  final _ageController       = TextEditingController();
  final _smokingDurationCtrl = TextEditingController();
  final _smokingFreqCtrl     = TextEditingController();

  bool _isSubmitting = false;
  bool _isSearching  = false;
  bool _patientFound = false; // shows green banner when existing patient loaded

  // ── Form state ────────────────────────────────────────────────────────────
  String sex             = "Male";
  String profilePhotoUrl = "";

  // A. Demographics
  String smokingHistory  = "No";
  bool   smokelessTobacco = false;
  String alcoholUse      = "No";
  Map<String, bool> conditions = {
    "Diabetes": false, "Immunocompromised": false, "Autoimmune": false,
    "Steroids": false, "Chemotherapy": false, "Immunosuppressants": false,
  };

  // B. Lesion History
  String duration   = "< 2 weeks";
  String onset      = "Sudden";
  String recurrence = "First episode";
  String healing    = "Healing";
  String pain       = "Painful";

  // C. Clinical Examination
  String anatomicalSite = "Select anatomical site";
  int    lesionSize     = 0;
  String shape          = "Round/Ovoid";
  String margins        = "Well-defined";
  String edgeType       = "Select edge type";
  bool   induration     = false;
  bool   bleeding       = false;

  // D. Associated Findings
  bool   lymphNode    = false;
  String tenderNode   = "No";
  String nodeMobility = "Mobile";
  bool   paraesthesia = false;
  bool   weightLoss   = false;
  bool   fever        = false;

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _ageController.dispose();
    _smokingDurationCtrl.dispose();
    _smokingFreqCtrl.dispose();
    super.dispose();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SEARCH PATIENT · loads ALL previous clinical data
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _searchPatient() async {
    if (_idController.text.trim().isEmpty) return;
    setState(() { _isSearching = true; _patientFound = false; });

    try {
      final data = await LocalDb.instance.getPatient(
          _idController.text.trim());

      if (data != null) {
        // ── Basic info ──────────────────────────────────────────────────
        _nameController.text = data['name'] ?? '';
        _ageController.text  = data['age']?.toString() ?? '';
        sex                  = data['sex'] ?? 'Male';
        profilePhotoUrl      = data['photo_path'] ?? '';

        // ── Load last clinical data ─────────────────────────────────────
        final Map<String, dynamic> clinical =
            (data['clinical_json'] != null &&
                    data['clinical_json'].toString().isNotEmpty)
                ? Map<String, dynamic>.from(
                    jsonDecode(data['clinical_json'] as String))
                : {};

        if (clinical.isNotEmpty) {
          final demo =
              clinical['demographics'] as Map<String, dynamic>? ?? {};
          smokingHistory   = demo['smokingStatus']    ?? 'No';
          smokelessTobacco = demo['smokelessTobacco'] ?? false;
          alcoholUse       = demo['alcohol']          ?? 'No';
          _smokingDurationCtrl.text = demo['smokingDuration']  ?? '';
          _smokingFreqCtrl.text     = demo['smokingFrequency'] ?? '';
          conditions = {
            "Diabetes":          demo['diabetes']           ?? false,
            "Immunocompromised": demo['immunocompromised']  ?? false,
            "Autoimmune":        demo['autoimmune']         ?? false,
            "Steroids":          demo['steroids']           ?? false,
            "Chemotherapy":      demo['chemotherapy']       ?? false,
            "Immunosuppressants":demo['immunosuppressants'] ?? false,
          };

          final lesion =
              clinical['lesionHistory'] as Map<String, dynamic>? ?? {};
          duration   = lesion['duration']       ?? '< 2 weeks';
          onset      = lesion['onset']          ?? 'Sudden';
          recurrence = lesion['recurrence']     ?? 'First episode';
          pain       = lesion['pain']           ?? 'Painful';
          healing    = lesion['healingPattern'] ?? 'Healing';

          final exam =
              clinical['clinicalExam'] as Map<String, dynamic>? ?? {};
          anatomicalSite = exam['site']       ?? 'Select anatomical site';
          lesionSize     = (exam['size'] is int) ? exam['size'] : 0;
          shape          = exam['shape']      ?? 'Round/Ovoid';
          margins        = exam['margins']    ?? 'Well-defined';
          edgeType       = exam['edge']       ?? 'Select edge type';
          induration     = exam['induration'] ?? false;
          bleeding       = exam['bleeding']   ?? false;

          final findings =
              clinical['associatedFindings'] as Map<String, dynamic>? ?? {};
          lymphNode    = findings['lymphPalpable'] ?? false;
          tenderNode   = findings['tender']        ?? 'No';
          nodeMobility = findings['nodeMobility']  ?? 'Mobile';
          paraesthesia = findings['paraesthesia']  ?? false;
          weightLoss   = findings['weightLoss']    ?? false;
          fever        = findings['fever']         ?? false;
        }

        setState(() => _patientFound = true);
        _showSnackBar(
          clinical.isNotEmpty
              ? "Previous findings loaded. Check them before continuing."
              : "Patient found. Enter the clinical findings.",
          isSuccess: true,
        );
      } else {
        _clearAllFields();
        setState(() => _patientFound = false);
        _showSnackBar("No matching patient. Enter the patient details.");
      }
    } catch (e) {
      _showSnackBar("Error searching patient: $e");
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Widget _buildPatientImage() {
    final palette = context.palette;
    if (profilePhotoUrl.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.camera_alt_outlined,
              color: palette.secondary, size: 22),
          const SizedBox(height: 4),
          Text("Photo",
              style: TextStyle(
                color: palette.secondary,
                fontSize: 9.5, fontWeight: FontWeight.w500,
              )),
        ],
      );
    }
    
    if (profilePhotoUrl.startsWith('/static') || profilePhotoUrl.startsWith('http')) {
      final String fullUrl = profilePhotoUrl.startsWith('http')
          ? profilePhotoUrl
          : '${LocalDb.baseUrl}$profilePhotoUrl';
      return Image.network(
        fullUrl,
        headers: const {'Bypass-Tunnel-Reminder': 'true'},
        fit: BoxFit.cover,
        width: 68,
        height: 68,
        errorBuilder: (context, error, stackTrace) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.broken_image, color: palette.secondary, size: 22),
            const SizedBox(height: 4),
            Text("Error", style: TextStyle(color: palette.secondary, fontSize: 9.5)),
          ],
        ),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(child: EqualizerBars(color: palette.brand, semanticsLabel: 'Loading photo'));
        },
      );
    } else if (!kIsWeb && File(profilePhotoUrl).existsSync()) {
      return Image.file(
        File(profilePhotoUrl),
        fit: BoxFit.cover,
        width: 68,
        height: 68,
      );
    } else {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.camera_alt_outlined,
              color: palette.secondary, size: 22),
          const SizedBox(height: 4),
          Text("Photo",
              style: TextStyle(
                color: palette.secondary,
                fontSize: 9.5, fontWeight: FontWeight.w500,
              )),
        ],
      );
    }
  }

  Future<void> _pickProfilePhoto() async {
    final approved = await confirmScreeningConsent(context, portrait:true);
    if (!mounted || !approved) return;
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 50,
      maxWidth: 400,
    );

    if (pickedFile != null) {
      if (!mounted) return;
      final imageBytes = kIsWeb ? await pickedFile.readAsBytes() : null;
      final String pid = _idController.text.trim().isEmpty ? "temp" : _idController.text.trim();
      final String? serverPath = await LocalDb.instance.uploadPatientPhoto(
        patientId: pid,
        localPath: kIsWeb ? null : pickedFile.path,
        imageBytes: kIsWeb ? imageBytes : null,
        fileName: kIsWeb ? pickedFile.name : null,
      );

      if (!mounted) return;
      if (serverPath != null && serverPath.isNotEmpty) {
        setState(() {
          profilePhotoUrl = serverPath;
        });
        _showSnackBar("Profile photo uploaded to server", isSuccess: true);
      } else if (mounted) {
        _showSnackBar("Photo upload failed. Please retry.");
      }
    }
  }

  void _clearAllFields() {
    _nameController.clear();
    _ageController.clear();
    _smokingDurationCtrl.clear();
    _smokingFreqCtrl.clear();
    setState(() {
      sex              = "Male";
      profilePhotoUrl  = "";
      smokingHistory   = "No";
      smokelessTobacco = false;
      alcoholUse       = "No";
      conditions = {
        "Diabetes": false, "Immunocompromised": false,
        "Autoimmune": false, "Steroids": false,
        "Chemotherapy": false, "Immunosuppressants": false,
      };
      duration       = "< 2 weeks";
      onset          = "Sudden";
      recurrence     = "First episode";
      healing        = "Healing";
      pain           = "Painful";
      anatomicalSite = "Select anatomical site";
      lesionSize     = 0;
      shape          = "Round/Ovoid";
      margins        = "Well-defined";
      edgeType       = "Select edge type";
      induration     = false;
      bleeding       = false;
      lymphNode      = false;
      tenderNode     = "No";
      nodeMobility   = "Mobile";
      paraesthesia   = false;
      weightLoss     = false;
      fever          = false;
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SUBMIT CASE · saves clinical data back to patients collection too
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _submitCase() async {
    if (_idController.text.trim().isEmpty ||
        _nameController.text.trim().isEmpty ||
        _ageController.text.trim().isEmpty) {
      _showSnackBar("Please complete all Patient Identification fields");
      return;
    }
    final identifier = _idController.text.trim();
    if (identifier.length > 80 || identifier == '.' || identifier == '..' ||
        RegExp(r'[/\\?#<>\x00-\x1f\x7f]').hasMatch(identifier)) {
      _showSnackBar("Use a patient ID without slashes or URL symbols.");
      return;
    }
    if (_nameController.text.trim().length > 160 || RegExp(r'[<>\x00-\x1f\x7f]').hasMatch(_nameController.text)) {
      _showSnackBar("Check the patient name and remove special markup.");
      return;
    }
    final age = int.tryParse(_ageController.text.trim());
    if (age == null || age <= 0 || age > 130) {
      _showSnackBar("Please enter a valid patient age");
      return;
    }
    if (anatomicalSite == "Select anatomical site" || anatomicalSite.trim().isEmpty) {
      _showSnackBar("Please select an anatomical site");
      return;
    }
    if (edgeType == "Select edge type" || edgeType.trim().isEmpty) {
      _showSnackBar("Please select an edge type");
      return;
    }
    setState(() => _isSubmitting = true);

    try {
      final approved = await confirmScreeningConsent(context);
      if (!mounted || !approved) return;

      final String doctorId = Session.instance.doctorId;

      final Map<String, dynamic> clinicalData = {
        'demographics': {
          'smokingStatus':     smokingHistory,
          'smokingDuration':   smokingHistory != "No"
              ? _smokingDurationCtrl.text.trim() : "0",
          'smokingFrequency':  smokingHistory != "No"
              ? _smokingFreqCtrl.text.trim() : "",
          'smokelessTobacco':  smokelessTobacco,
          'alcohol':           alcoholUse,
          'diabetes':          conditions["Diabetes"],
          'immunocompromised': conditions["Immunocompromised"],
          'autoimmune':        conditions["Autoimmune"],
          'steroids':          conditions["Steroids"],
          'chemotherapy':      conditions["Chemotherapy"],
          'immunosuppressants':conditions["Immunosuppressants"],
        },
        'lesionHistory': {
          'duration':       duration,
          'onset':          onset,
          'recurrence':     recurrence,
          'pain':           pain,
          'healingPattern': healing,
        },
        'clinicalExam': {
          'site':      anatomicalSite,
          'size':      lesionSize,
          'shape':     shape,
          'margins':   margins,
          'edge':      edgeType,
          'induration':induration,
          'bleeding':  bleeding,
        },
        'associatedFindings': {
          'lymphPalpable': lymphNode,
          'tender':        lymphNode ? tenderNode : 'No',
          'nodeMobility':  lymphNode ? nodeMobility : "",
          'paraesthesia':  paraesthesia,
          'weightLoss':    weightLoss,
          'fever':         fever,
        },
      };

      // 1. Save/Update Patient via backend API
      await LocalDb.instance.savePatient(
        patientId:    _idController.text.trim(),
        name:         _nameController.text.trim(),
        age:          age,
        sex:          sex,
        photoPath:    profilePhotoUrl,
        clinicalData: clinicalData,
      );

      // 2. Insert Case via backend API
      final int caseId = await LocalDb.instance.insertCase(
        patientId:    _idController.text.trim(),
        patientName:  _nameController.text.trim(),
        doctorId:     doctorId,
        clinicalData: clinicalData,
      );

      if (mounted) {
        Navigator.pushNamed(context, '/image_upload',
            arguments: caseId);
      }
    } catch (e) {
      _showSnackBar("Error saving case: $e");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnackBar(String message, {bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(
          isSuccess
              ? Icons.check_circle_outline
              : Icons.error_outline,
          color: Colors.white, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message,
              style: const TextStyle(
                  fontSize: 13, color: Colors.white))),
      ]),
      backgroundColor:
          isSuccess ? Sentry.low : Sentry.brand,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    ));
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.paper,
      body: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              children: [
                // Returning patient banner
                if (_patientFound) ...[
                  _buildReturnPatientBanner(),
                  const SizedBox(height: 12),
                ],
                _buildPatientIdCard(),
                const SizedBox(height: 12),
                _buildSection(
                  title: "A. Patient Demographics",
                  icon: Icons.people_outline_rounded,
                  step: "01",
                  children: _demographicsChildren(),
                ),
                const SizedBox(height: 12),
                _buildSection(
                  title: "B. Lesion History",
                  icon: Icons.history_rounded,
                  step: "02",
                  children: _lesionHistoryChildren(),
                ),
                const SizedBox(height: 12),
                _buildSection(
                  title: "C. Clinical Examination",
                  icon: Icons.biotech_outlined,
                  step: "03",
                  children: _clinicalExamChildren(),
                ),
                const SizedBox(height: 12),
                _buildSection(
                  title: "D. Associated Findings",
                  icon: Icons.visibility_outlined,
                  step: "04",
                  children: _associatedFindingsChildren(),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          _buildProceedButton(),
        ],
      ),
    );
  }

  // ── Returning patient banner ──────────────────────────────────────────────
  Widget _buildReturnPatientBanner() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.lowSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: palette.low.withAlpha((255 * 0.3).round()), width: 1),
      ),
      child: Row(children: [
        Container(
          width: 32, height: 32,
          decoration: BoxDecoration(
            color: palette.low.withAlpha((255 * 0.12).round()),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.person_search_rounded,
              color: palette.tone(const Color(0xFF2E7D32), palette.low), size: 17),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Returning Patient",
                  style: TextStyle(
                    color: palette.tone(const Color(0xFF1B5E20), palette.low), fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  )),
              Text(
                "Review the previous findings and update them as needed.",
                style: TextStyle(
                  color: palette.low.withAlpha((255 * 0.8).round()),
                  fontSize: 12),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context) => const WorkflowHeader(
    title: 'New Case Assessment',
    detail: 'Enter the patient details and clinical findings.',
    step: 1,
  );

  Widget _buildPatientIdCard() {
    final palette = context.palette;
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            title: "Patient Identification",
            subtitle: "Search by ID or add a new patient",
            icon: Icons.badge_outlined,
            step: "ID",
          ),
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Photo
              GestureDetector(
                onTap: _pickProfilePhoto,
                child: Container(
                  width: 68, height: 68,
                  decoration: BoxDecoration(
                    color: palette.brand.withAlpha((255 * 0.06).round()),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.line, width: 1.2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: _buildPatientImage(),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Patient ID + Search
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel("Patient ID *"),
                    _buildTextField(
                      controller: _idController,
                      hint: "e.g. PT001",
                      suffix: _isSearching
                          ? Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18, height: 18,
                                child: EqualizerBars(color: palette.brand, semanticsLabel: 'Looking up patient')))
                          : GestureDetector(
                              onTap: _searchPatient,
                              child: Container(
                                margin: const EdgeInsets.all(8),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: palette.action,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text("Search",
                                    style: TextStyle(
                                      color: Colors.white, fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    )),
                              ),
                            ),
                      onSubmit: (_) => _searchPatient(),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          _fieldLabel("Full Name *"),
          _buildTextField(
              controller: _nameController,
              hint: "Enter patient name"),

          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Age *"),
                  _buildTextField(
                    controller: _ageController,
                    hint: "Years",
                    keyboardType: TextInputType.number,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Sex *"),
                  _buildDropdown<String>(
                    value: sex,
                    items: ["Male", "Female", "Other"],
                    onChanged: (v) => setState(() => sex = v!),
                  ),
                ],
              ),
            ),
          ]),
        ],
      ),
    );
  }

  // ── Section wrapper ───────────────────────────────────────────────────────
  Widget _buildSection({
    required String title,
    required IconData icon,
    required String step,
    required List<Widget> children,
  }) {
    return _buildCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor: context.palette.brand.withAlpha((255 * 0.04).round()),
        ),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          expandedAlignment: Alignment.topLeft,
          shape: const RoundedRectangleBorder(borderRadius: Sentry.panelRadius),
          collapsedShape: const RoundedRectangleBorder(borderRadius: Sentry.panelRadius),
          leading: Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: context.palette.brand.withAlpha((255 * 0.08).round()),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: context.palette.brand, size: 18),
          ),
          title: Text(title,
              style: TextStyle(
                color: context.palette.ink, fontSize: 15,
                fontWeight: FontWeight.w600, letterSpacing: -.15,
              )),
          trailing: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: context.palette.brand.withAlpha((255 * 0.07).round()),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(step,
                style: TextStyle(
                  color: context.palette.brand, fontSize: 12,
                  fontWeight: FontWeight.w700, letterSpacing: 0.5,
                )),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: children,
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SECTION CONTENT
  // ══════════════════════════════════════════════════════════════════════════

  List<Widget> _demographicsChildren() => [
    _sectionDivider(),
    _buildChoiceGroup("Smoking History",
        ["No", "Past", "Current"], smokingHistory,
        (v) => setState(() => smokingHistory = v)),

    if (smokingHistory != "No") ...[
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fieldLabel("Duration (Years)"),
            _buildTextField(
              controller: _smokingDurationCtrl,
              hint: "e.g. 5",
              keyboardType: TextInputType.number,
            ),
          ],
        )),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fieldLabel("Frequency / day"),
            _buildTextField(
              controller: _smokingFreqCtrl,
              hint: "e.g. 10",
              keyboardType: TextInputType.number,
            ),
          ],
        )),
      ]),
    ],

    _buildSwitchTile("Smokeless Tobacco Use",
        smokelessTobacco,
        (v) => setState(() => smokelessTobacco = v)),

    _buildChoiceGroup("Alcohol Use",
        ["No", "Occasional", "Regular"], alcoholUse,
        (v) => setState(() => alcoholUse = v)),

    _sectionDivider(label: "Medical Conditions"),
    ...conditions.keys.map((k) => _buildSwitchTile(
        k, conditions[k]!,
        (v) => setState(() => conditions[k] = v))),
  ];

  List<Widget> _lesionHistoryChildren() => [
    _sectionDivider(),
    _buildChoiceGroup("Duration",
        ["< 2 weeks", "2-3 weeks", "> 3 weeks"], duration,
        (v) => setState(() => duration = v)),
    _buildChoiceGroup("Onset",
        ["Sudden", "Gradual"], onset,
        (v) => setState(() => onset = v)),
    const SizedBox(height: 14),
    _fieldLabel("Recurrence Pattern"),
    _buildDropdown<String>(
      value: recurrence,
      items: ["First episode",
              "Recurrent (same site)",
              "Recurrent (different sites)"],
      onChanged: (v) => setState(() => recurrence = v!),
    ),
    _buildChoiceGroup("Healing Pattern",
        ["Healing", "Non-healing", "Progressive"], healing,
        (v) => setState(() => healing = v)),
    _buildChoiceGroup("Pain Characteristics",
        ["Painful", "Painless"], pain,
        (v) => setState(() => pain = v)),
  ];

  List<Widget> _clinicalExamChildren() => [
    _sectionDivider(),
    _fieldLabel("Anatomical Site"),
    _buildDropdown<String>(
      value: (anatomicalSite == "Select anatomical site")
          ? null : anatomicalSite,
      hint: "Select anatomical site",
      items: [
        "Tongue (Lateral) ⚠️", "Tongue (Ventral) ⚠️",
        "Floor of Mouth ⚠️", "Buccal Mucosa",
        "Palate", "Gingiva", "Lip",
      ],
      onChanged: (v) => setState(() => anatomicalSite = v!),
      isRisk: (item) => item.contains('⚠️'),
    ),

    const SizedBox(height: 16),
    // Size stepper
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.line),
      ),
      child: Row(children: [
        Icon(Icons.straighten_rounded, size: 16, color: context.palette.secondary),
        const SizedBox(width: 10),
        Text("Lesion Size",
            style: TextStyle(
              color: context.palette.ink.withAlpha((255 * 0.8).round()), fontSize: 13,
              fontWeight: FontWeight.w500)),
        const Spacer(),
        Semantics(
          label: "Decrement Lesion Size",
          button: true,
          child: GestureDetector(
            onTap: () =>
                setState(() { if (lesionSize > 0) lesionSize--; }),
            child: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: context.palette.line,
                borderRadius: BorderRadius.circular(8)),
              child: Icon(Icons.remove_rounded,
                  size: 16, color: context.palette.ink),
            ),
          ),
        ),
        SizedBox(
          width: 56,
          child: Center(
            child: Text("$lesionSize mm",
                style: TextStyle(
                  color: context.palette.ink, fontSize: 14,
                  fontWeight: FontWeight.w700)),
          ),
        ),
        Semantics(
          label: "Increment Lesion Size",
          button: true,
          child: GestureDetector(
            onTap: () => setState(() => lesionSize++),
            child: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: context.palette.action,
                borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.add_rounded,
                  size: 16, color: Colors.white),
            ),
          ),
        ),
      ]),
    ),

    _buildChoiceGroup("Shape",
        ["Round/Ovoid", "Irregular"], shape,
        (v) => setState(() => shape = v)),
    _buildChoiceGroup("Margins",
        ["Well-defined", "Ill-defined"], margins,
        (v) => setState(() => margins = v)),

    const SizedBox(height: 14),
    _fieldLabel("Edge Type"),
    _buildDropdown<String>(
      value: (edgeType == "Select edge type") ? null : edgeType,
      hint: "Select edge type",
      items: ["Sloping", "Punched out", "Undermined",
              "Rolled", "Everted (Risk ⚠️)"],
      onChanged: (v) => setState(() => edgeType = v!),
      isRisk: (item) => item.contains('⚠️'),
    ),
    _buildSwitchTile("Induration Present",
        induration, (v) => setState(() => induration = v)),
    _buildSwitchTile("Bleeding on Touch",
        bleeding, (v) => setState(() => bleeding = v)),
  ];

  List<Widget> _associatedFindingsChildren() => [
    _sectionDivider(),
    _buildSwitchTile("Palpable Lymph Node",
        lymphNode, (v) => setState(() => lymphNode = v)),
    if (lymphNode) ...[
      _buildChoiceGroup("Tender (Lymph Node)",
          ["Yes", "No"], tenderNode,
          (v) => setState(() => tenderNode = v)),
      _buildChoiceGroup("Node Mobility",
          ["Mobile", "Fixed"], nodeMobility,
          (v) => setState(() => nodeMobility = v)),
    ],
    _buildSwitchTile("Paraesthesia / Anaesthesia",
        paraesthesia, (v) => setState(() => paraesthesia = v)),
    _buildSwitchTile("Unexplained Weight Loss",
        weightLoss, (v) => setState(() => weightLoss = v)),
    _buildSwitchTile("Persistent Fever",
        fever, (v) => setState(() => fever = v)),
  ];

  // ══════════════════════════════════════════════════════════════════════════
  //  SHARED UI COMPONENTS
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(18),
      decoration: context.palette.panel,
      child: child,
    );
  }

  Widget _buildCardHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required String step,
  }) {
    return Row(children: [
      Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
          color: context.palette.brand.withAlpha((255 * 0.08).round()),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: context.palette.brand, size: 18),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                  color: context.palette.ink, fontSize: 14,
                  fontWeight: FontWeight.w600)),
            Text(subtitle,
                style: TextStyle(
                    color: context.palette.secondary, fontSize: 12)),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: context.palette.brand.withAlpha((255 * 0.07).round()),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(step,
            style: TextStyle(
              color: context.palette.brand, fontSize: 12,
              fontWeight: FontWeight.w700, letterSpacing: 0.5,
            )),
      ),
    ]);
  }

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6, top: 2),
    child: Text(text,
        style: TextStyle(
          color: context.palette.ink, fontSize: 12,
          fontWeight: FontWeight.w600, letterSpacing: 0.2,
        )),
  );

  Widget _buildTextField({
    required TextEditingController controller,
    String hint = '',
    TextInputType keyboardType = TextInputType.text,
    Widget? suffix,
    Function(String)? onSubmit,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.line),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        onSubmitted: onSubmit,
        style: TextStyle(
            color: context.palette.ink, fontSize: 14,
            fontWeight: FontWeight.w400),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
              color: context.palette.secondary, fontSize: 13.5),
          suffixIcon: suffix,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 14, vertical: 13),
        ),
      ),
    );
  }

  Widget _buildDropdown<T>({
    T? value,
    String? hint,
    required List<String> items,
    required Function(T?) onChanged,
    bool Function(String)? isRisk,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.line),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: items.contains(value) ? value : null,
          hint: hint != null
              ? Text(hint,
                  style: TextStyle(
                      color: context.palette.secondary,
                      fontSize: 13.5))
              : null,
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: context.palette.secondary, size: 20),
          items: items.map((s) {
            final risk = isRisk?.call(s) ?? false;
            return DropdownMenuItem<T>(
              value: s as T,
              child: Text(s.replaceAll(' (Risk ⚠️)', ' (risk)').replaceAll(' ⚠️', ' (risk)'),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: risk ? context.palette.high : context.palette.ink,
                    fontWeight: risk
                        ? FontWeight.w600 : FontWeight.w400,
                  )),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildChoiceGroup(String label, List<String> opts,
      String current, Function(String) onSelect) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        _fieldLabel(label),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: opts.map((o) {
            final selected = o == current;
            return GestureDetector(
              onTap: () => onSelect(o),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? context.palette.action : context.palette.field,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? context.palette.action : context.palette.line,
                    width: 1,
                  ),
                ),
                child: Text(o,
                    style: TextStyle(
                      color: selected ? Colors.white : context.palette.secondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    )),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSwitchTile(
      String label, bool val, Function(bool) onChanged) {
    return Semantics(
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                  color: context.palette.ink, fontSize: 13,
                  fontWeight: FontWeight.w400,
                )),
          ),
          Switch(
            value: val,
            onChanged: onChanged,
            activeThumbColor: context.palette.brand,
            activeTrackColor: context.palette.brand.withAlpha((255 * 0.25).round()),
            inactiveThumbColor: context.palette.secondary,
            inactiveTrackColor: context.palette.line,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ]),
      ),
    );
  }

  Widget _sectionDivider({String? label}) {
    final palette = context.palette;
    if (label == null) {
      return Container(
          height: 1, color: palette.line,
          margin: const EdgeInsets.symmetric(vertical: 12));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Row(children: [
        Text(label,
            style: TextStyle(
              color: palette.secondary, fontSize: 12,
              fontWeight: FontWeight.w700, letterSpacing: 0.8,
            )),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 0.8, color: palette.line)),
      ]),
    );
  }

  // ── Proceed button ────────────────────────────────────────────────────────
  Widget _buildProceedButton() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      decoration: palette.dock,
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _isSubmitting ? null : _submitCase,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [palette.action, palette.actionDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: palette.brand.withAlpha((255 * 0.18).round()),
                    blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: Center(
                child: _isSubmitting
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: EqualizerBars(color: Colors.white, semanticsLabel: 'Saving case'))
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text("Continue to image",
                              style: TextStyle(
                                color: Colors.white, fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                              )),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded,
                              color: Colors.white, size: 17),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}