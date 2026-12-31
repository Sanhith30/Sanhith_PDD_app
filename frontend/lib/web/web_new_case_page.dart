import '../consent_check.dart';
import '../design.dart';
import 'clinical_switch.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebNewCasePage extends StatefulWidget {
  const WebNewCasePage({super.key});

  @override
  State<WebNewCasePage> createState() => _WebNewCasePageState();
}

class _WebNewCasePageState extends State<WebNewCasePage> {
  final _idController        = TextEditingController();
  final _nameController      = TextEditingController();
  final _ageController       = TextEditingController();
  final _smokingDurationCtrl = TextEditingController();
  final _smokingFreqCtrl     = TextEditingController();

  bool _isSubmitting = false;
  bool _isSearching  = false;

  String sex             = "Male";
  String profilePhotoUrl = "";

  String smokingHistory  = "No";
  bool   smokelessTobacco = false;
  String alcoholUse      = "No";
  Map<String, bool> conditions = {
    "Diabetes": false, "Immunocompromised": false, "Autoimmune": false,
    "Steroids": false, "Chemotherapy": false, "Immunosuppressants": false,
  };

  String duration   = "< 2 weeks";
  String onset      = "Sudden";
  String recurrence = "First episode";
  String healing    = "Healing";
  String pain       = "Painful";

  String anatomicalSite = "Select anatomical site";
  int    lesionSize     = 0;
  String shape          = "Round/Ovoid";
  String margins        = "Well-defined";
  String edgeType       = "Select edge type";
  bool   induration     = false;
  bool   bleeding       = false;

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

  Future<void> _searchPatient() async {
    if (_idController.text.trim().isEmpty) return;
    setState(() => _isSearching = true);

    try {
      final data = await LocalDb.instance.getPatient(_idController.text.trim());
      if (!mounted) return;
      if (data != null) {
        _nameController.text = data['name'] ?? '';
        _ageController.text  = data['age']?.toString() ?? '';
        sex                  = data['sex'] ?? 'Male';
        profilePhotoUrl      = data['photo_path'] ?? '';

        final Map<String, dynamic> clinical = (data['clinical_json'] != null && data['clinical_json'].toString().isNotEmpty)
                ? Map<String, dynamic>.from(jsonDecode(data['clinical_json'] as String))
                : {};

        if (clinical.isNotEmpty) {
          final demo = clinical['demographics'] as Map<String, dynamic>? ?? {};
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

          final lesion = clinical['lesionHistory'] as Map<String, dynamic>? ?? {};
          duration   = lesion['duration']       ?? '< 2 weeks';
          onset      = lesion['onset']          ?? 'Sudden';
          recurrence = lesion['recurrence']     ?? 'First episode';
          pain       = lesion['pain']           ?? 'Painful';
          healing    = lesion['healingPattern'] ?? 'Healing';

          final exam = clinical['clinicalExam'] as Map<String, dynamic>? ?? {};
          anatomicalSite = exam['site']       ?? 'Select anatomical site';
          lesionSize     = (exam['size'] is int) ? exam['size'] : 0;
          shape          = exam['shape']      ?? 'Round/Ovoid';
          margins        = exam['margins']    ?? 'Well-defined';
          edgeType       = exam['edge']       ?? 'Select edge type';
          induration     = exam['induration'] ?? false;
          bleeding       = exam['bleeding']   ?? false;

          final findings = clinical['associatedFindings'] as Map<String, dynamic>? ?? {};
          lymphNode    = findings['lymphPalpable'] ?? false;
          tenderNode   = findings['tender']        ?? 'No';
          nodeMobility = findings['nodeMobility']  ?? 'Mobile';
          paraesthesia = findings['paraesthesia']  ?? false;
          weightLoss   = findings['weightLoss']    ?? false;
          fever        = findings['fever']         ?? false;
        }

        _success(clinical.isNotEmpty ? "Previous findings loaded. Check them before continuing." : "Patient found. Enter the clinical findings.");
      } else {
        _clearAllFields();
        _success("No matching patient. Enter the patient details.");
      }
    } catch (e) {
      if (mounted) _error("Patient search failed: $e");
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _pickProfilePhoto() async {
    final approved = await confirmScreeningConsent(context, portrait:true);
    if (!mounted || !approved) return;
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (pickedFile != null) {
      final imageBytes = await pickedFile.readAsBytes();
      final String pid = _idController.text.trim().isEmpty ? "temp" : _idController.text.trim();
      final String? serverPath = await LocalDb.instance.uploadPatientPhoto(
        patientId: pid,
        localPath: null,
        imageBytes: imageBytes,
        fileName: pickedFile.name,
      );

      if (!mounted) return;
      if (serverPath != null && serverPath.isNotEmpty) {
        setState(() {
          profilePhotoUrl = serverPath;
        });
        _success("Profile photo uploaded to server");
      } else if (mounted) {
        _error("Photo upload failed. Please retry.");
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

  Future<void> _submitCase() async {
    if (_idController.text.trim().isEmpty ||
        _nameController.text.trim().isEmpty ||
        _ageController.text.trim().isEmpty) {
      _error("Please complete all Patient Identification fields");
      return;
    }
    final identifier = _idController.text.trim();
    if (identifier.length > 80 || identifier == '.' || identifier == '..' ||
        RegExp(r'[/\\?#<>\x00-\x1f\x7f]').hasMatch(identifier)) {
      _error("Use a patient ID without slashes or URL symbols.");
      return;
    }
    if (_nameController.text.trim().length > 160 || RegExp(r'[<>\x00-\x1f\x7f]').hasMatch(_nameController.text)) {
      _error("Check the patient name and remove special markup.");
      return;
    }
    final age = int.tryParse(_ageController.text.trim());
    if (age == null || age <= 0 || age > 130) {
      _error("Please enter a valid patient age");
      return;
    }
    if (anatomicalSite == "Select anatomical site" || anatomicalSite.trim().isEmpty) {
      _error("Please select an anatomical site");
      return;
    }
    if (edgeType == "Select edge type" || edgeType.trim().isEmpty) {
      _error("Please select an edge type");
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
          'smokingDuration':   smokingHistory != "No" ? _smokingDurationCtrl.text.trim() : "0",
          'smokingFrequency':  smokingHistory != "No" ? _smokingFreqCtrl.text.trim() : "",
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

      await LocalDb.instance.savePatient(
        patientId:    _idController.text.trim(),
        name:         _nameController.text.trim(),
        age:          age,
        sex:          sex,
        photoPath:    profilePhotoUrl,
        clinicalData: clinicalData,
      );

      final int caseId = await LocalDb.instance.insertCase(
        patientId:    _idController.text.trim(),
        patientName:  _nameController.text.trim(),
        doctorId:     doctorId,
        clinicalData: clinicalData,
      );

      if (mounted) {
        Navigator.pushNamed(context, '/image_upload', arguments: caseId);
      }
    } catch (e) {
      _error("Error saving case: $e");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _error(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Sentry.high));
  }

  void _success(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.green));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.paper,
      appBar: AppBar(
        actions: [Padding(padding: EdgeInsets.only(right: 24), child: Center(child: Text('Step 1 of 2', style: TextStyle(color: palette.wine, fontWeight: FontWeight.w600))))],
        title: Text('New case', style: TextStyle(color: palette.ink, fontWeight: FontWeight.bold)),
        backgroundColor: palette.paper,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.ink),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 14 : 32),
        child: Column(
          children: [
            ClinicalColumns(
              minWidth: 1190,
              children: [
                // Left Column: Identification and Demographics
                Expanded(
                  flex: 10,
                  child: Column(
                    children: [
                      _buildIdCard(),
                      const SizedBox(height: 24),
                      _buildDemographicsCard(),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                // Center Column: Lesion History
                Expanded(
                  flex: 10,
                  child: Column(
                    children: [
                      _buildLesionHistoryCard(),
                      const SizedBox(height: 24),
                      _buildAssociatedFindingsCard(),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                // Right Column: Clinical Examination & Action
                Expanded(
                  flex: 11,
                  child: Column(
                    children: [
                      _buildClinicalExamCard(),
                      const SizedBox(height: 28),
                      _buildSubmitButton(),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIdCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Patient Identification', icon: Icons.badge_outlined),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _buildInputLabelField(
                  label: 'Patient ID (UHID)',
                  controller: _idController,
                  hint: 'Enter UHID',
                  keyboardType: TextInputType.text,
                  suffix: IconButton(
                    onPressed: _searchPatient,
                    icon: _isSearching 
                        ? SizedBox(width: 16, height: 16, child: EqualizerBars(color: palette.brand, semanticsLabel: 'Looking up patient'))
                        : Icon(Icons.search_rounded, color: palette.brand),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildInputLabelField(label: 'Full Name', controller: _nameController, hint: 'Enter patient name'),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 90,
                child: _buildInputLabelField(label: 'Age', controller: _ageController, hint: 'Age', keyboardType: TextInputType.number),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 10,
            children: [
              Text('Sex:  ', style: TextStyle(color: palette.ink, fontWeight: FontWeight.bold, fontSize: 13)),
              _buildChoiceChip('Male', sex == 'Male', (val) => setState(() => sex = 'Male')),
              const SizedBox(width: 10),
              _buildChoiceChip('Female', sex == 'Female', (val) => setState(() => sex = 'Female')),
              ElevatedButton.icon(
                onPressed: _pickProfilePhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 16, color: Colors.white),
                label: const Text('Photo', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: palette.action, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDemographicsCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Demographics & Habits', icon: Icons.people_outline_rounded),
          const SizedBox(height: 20),
          _buildDropdownLabel('Smoking History', smokingHistory, ['No', 'Past', 'Current'], (val) {
            if (val != null) setState(() => smokingHistory = val);
          }),
          if (smokingHistory != "No") ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _buildInputLabelField(label: 'Smoking Duration (Yrs)', controller: _smokingDurationCtrl, hint: 'e.g. 5', keyboardType: TextInputType.number)),
                const SizedBox(width: 16),
                Expanded(child: _buildInputLabelField(label: 'Smoking Frequency/Day', controller: _smokingFreqCtrl, hint: 'e.g. 10 cigarettes')),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Smokeless Tobacco Use', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: smokelessTobacco, tint: palette.brand, onChanged: (val) => setState(() => smokelessTobacco = val)),
            ],
          ),
          const SizedBox(height: 16),
          _buildDropdownLabel('Alcohol Consumption', alcoholUse, ['No', 'Occasional', 'Regular'], (val) {
            if (val != null) setState(() => alcoholUse = val);
          }),
          const SizedBox(height: 20),
          Text('Systemic Conditions', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: conditions.keys.map((key) {
              return FilterChip(
                label: Text(key, style: TextStyle(color: conditions[key]! ? Colors.white : palette.ink, fontSize: 12)),
                selected: conditions[key]!,
                selectedColor: palette.action,
                checkmarkColor: Colors.white,
                onSelected: (selected) => setState(() => conditions[key] = selected),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLesionHistoryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: context.palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Lesion History', icon: Icons.history_rounded),
          const SizedBox(height: 20),
          _buildDropdownLabel('Duration', duration, ['< 2 weeks', '2-3 weeks', '> 3 weeks'], (val) {
            if (val != null) setState(() => duration = val);
          }),
          const SizedBox(height: 16),
          _buildDropdownLabel('Onset Character', onset, ['Sudden', 'Gradual'], (val) {
            if (val != null) setState(() => onset = val);
          }),
          const SizedBox(height: 16),
          _buildDropdownLabel('Recurrence Pattern', recurrence, ['First episode', 'Recurrent (same site)', 'Recurrent (different sites)'], (val) {
            if (val != null) setState(() => recurrence = val);
          }),
          const SizedBox(height: 16),
          _buildDropdownLabel('Pain Characteristics', pain, ['Painful', 'Painless'], (val) {
            if (val != null) setState(() => pain = val);
          }),
          const SizedBox(height: 16),
          _buildDropdownLabel('Healing Pattern', healing, ['Healing', 'Non-healing', 'Progressive'], (val) {
            if (val != null) setState(() => healing = val);
          }),
        ],
      ),
    );
  }

  Widget _buildAssociatedFindingsCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Associated Findings', icon: Icons.visibility_outlined),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Palpable Lymph Nodes', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: lymphNode, tint: palette.brand, onChanged: (val) => setState(() => lymphNode = val)),
            ],
          ),
          if (lymphNode) ...[
            const SizedBox(height: 16),
            _buildDropdownLabel('Tender Lymph Node', tenderNode, ['No', 'Yes'], (val) {
              if (val != null) setState(() => tenderNode = val);
            }),
            const SizedBox(height: 16),
            _buildDropdownLabel('Node Mobility', nodeMobility, ['Mobile', 'Fixed'], (val) {
              if (val != null) setState(() => nodeMobility = val);
            }),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Paraesthesia / Anaesthesia', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: paraesthesia, tint: palette.brand, onChanged: (val) => setState(() => paraesthesia = val)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Unexplained Weight Loss', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: weightLoss, tint: palette.brand, onChanged: (val) => setState(() => weightLoss = val)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Systemic Fever', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: fever, tint: palette.brand, onChanged: (val) => setState(() => fever = val)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildClinicalExamCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Clinical Examination', icon: Icons.biotech_outlined),
          const SizedBox(height: 20),
          _buildDropdownLabel(
            'Anatomical Site',
            anatomicalSite,
            ['Select anatomical site', 'Tongue (Lateral) ⚠️', 'Tongue (Ventral) ⚠️', 'Floor of Mouth ⚠️', 'Buccal Mucosa', 'Palate', 'Gingiva', 'Lip'],
            (val) {
              if (val != null) setState(() => anatomicalSite = val);
            },
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text('Lesion size', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
              Text('$lesionSize mm', style: TextStyle(color: palette.brand, fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
          Slider(
            value: lesionSize.toDouble(),
            min: 0, max: 50,
            activeColor: palette.brand,
            inactiveColor: palette.line,
            onChanged: (val) => setState(() => lesionSize = val.toInt()),
          ),
          const SizedBox(height: 16),
          _buildDropdownLabel('Shape Profile', shape, ['Round/Ovoid', 'Irregular'], (val) {
            if (val != null) setState(() => shape = val);
          }),
          const SizedBox(height: 16),
          _buildDropdownLabel('Lesion Margins', margins, ['Well-defined', 'Ill-defined'], (val) {
            if (val != null) setState(() => margins = val);
          }),
          const SizedBox(height: 16),
          _buildDropdownLabel(
            'Edge Type',
            edgeType,
            ['Select edge type', 'Sloping', 'Punched out', 'Undermined', 'Rolled', 'Everted (Risk ⚠️)'],
            (val) {
              if (val != null) setState(() => edgeType = val);
            },
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Induration (Hardness) on Palpation', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: induration, tint: palette.brand, onChanged: (val) => setState(() => induration = val)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('Bleeding on Palpation', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold))),
              clinicalSwitch(context, value: bleeding, tint: palette.brand, onChanged: (val) => setState(() => bleeding = val)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submitCase,
        style: ElevatedButton.styleFrom(
          backgroundColor: context.palette.action,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
          disabledBackgroundColor: context.palette.actionDeep,
        ),
        child: _isSubmitting
            ? const SizedBox(width: 22, height: 22, child: EqualizerBars(color: Colors.white, semanticsLabel: 'Saving case'))
            : const Text('Continue to image', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5)),
      ),
    );
  }

  Widget _buildInputLabelField({required String label, required TextEditingController controller, required String hint, TextInputType keyboardType = TextInputType.text, Widget? suffix}) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: palette.ink, fontSize: 12.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(color: palette.field, borderRadius: Sentry.radius, border: Border.all(color: palette.line)),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: palette.secondary),
              suffixIcon: suffix,
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownLabel(String label, String value, List<String> items, ValueChanged<String?> onChanged) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: palette.ink, fontSize: 12.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: palette.field, borderRadius: Sentry.radius, border: Border.all(color: palette.line)),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: items.contains(value) ? value : (items.isNotEmpty ? items.first : null),
              isExpanded: true,
              onChanged: onChanged,
              // Keep the stored value intact. CanvasKit treats the emoji
              // variation selector as a missing glyph in these labels.
              items: items.map((item) => DropdownMenuItem(
                value: item,
                child: Text(item.replaceAll(' (Risk ⚠️)', ' (risk)').replaceAll(' ⚠️', ' (risk)'),
                    style: const TextStyle(fontSize: 13.5)),
              )).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChoiceChip(String label, bool selected, ValueChanged<bool> onSelected) {
    final palette = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      selectedColor: palette.action,
      backgroundColor: palette.paper,
      labelStyle: TextStyle(color: selected ? Colors.white : palette.ink, fontSize: 12, fontWeight: FontWeight.bold),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: BorderSide(color: selected ? palette.action : palette.line),
    );
  }
}
